"""多平台视频、播客或本地音视频 → 双语精听材料。

用法：
    python main.py                      # 从剪贴板/输入读取链接
    python main.py <url>                # 直接指定链接
    python main.py <url> -p 3           # 指定第 3 集
"""
from __future__ import annotations

import os

os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")

import argparse
import json
import math
import queue
import sys
import threading
import time
import webbrowser
from pathlib import Path
from typing import Callable

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT))

from core import fetch, podcast  # noqa: E402
from core.io_utils import atomic_write_json  # noqa: E402

for _stream in (sys.stdout, sys.stderr):
    if hasattr(_stream, "reconfigure"):
        try:
            _stream.reconfigure(encoding="utf-8", errors="replace")
        except Exception:  # noqa: BLE001
            pass


def _resolve_relative_path(raw: str | None, fallback: str) -> str:
    text = (raw or "").strip() or fallback
    path = Path(text)
    if not path.is_absolute():
        path = (ROOT / path).resolve()
    return str(path)


def load_config(config_path: Path | None = None) -> dict:
    env_config = (os.environ.get("ENGLISH_LEARN_CONFIG_PATH") or "").strip()
    target = config_path or (Path(env_config) if env_config else ROOT / "config.json")
    cfg = json.loads(target.read_text(encoding="utf-8-sig"))
    if not isinstance(cfg, dict):
        raise ValueError("配置文件格式无效，根节点必须是 JSON 对象。")

    deepseek = cfg.setdefault("deepseek", {})
    if not isinstance(deepseek, dict):
        deepseek = {}
        cfg["deepseek"] = deepseek
    deepseek["api_key"] = (
        os.environ.get("DEEPSEEK_API_KEY") or deepseek.get("api_key", "")
    )

    paths = cfg.setdefault("paths", {})
    if not isinstance(paths, dict):
        paths = {}
        cfg["paths"] = paths
    paths["output_dir"] = _resolve_relative_path(paths.get("output_dir"), "output")

    whisper = cfg.setdefault("whisper", {})
    if not isinstance(whisper, dict):
        whisper = {}
        cfg["whisper"] = whisper
    if whisper.get("download_root"):
        whisper["download_root"] = _resolve_relative_path(
            whisper.get("download_root"), "models"
        )
    else:
        whisper["download_root"] = str((ROOT / "models").resolve())

    cfg.setdefault("segment", {})
    return cfg


def clipboard_text() -> str:
    try:
        import subprocess

        out = subprocess.run(
            ["powershell", "-NoProfile", "-Command", "Get-Clipboard"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=5,
        )
        return (out.stdout or "").strip()
    except Exception:  # noqa: BLE001
        return ""


def _clip_label(start: float | None, end: float | None) -> str:
    def fmt(value: float | None) -> str:
        if value is None:
            return "尾"
        total = max(0, int(float(value)))
        minutes, seconds = divmod(total, 60)
        return f"{minutes:02d}:{seconds:02d}"

    return f"片段 {fmt(start)}-{fmt(end)}"


def run_pipeline(
    url: str,
    cfg: dict,
    page: int | None = None,
    skip_translate: bool = False,
    log: Callable[[str], None] = print,
    phone: bool = False,
    series: str | None = None,
    direct_audio: bool = False,
    title_override: str | None = None,
    feed_url: str | None = None,
    guid: str | None = None,
    clip_start: float | None = None,
    clip_end: float | None = None,
    resume: bool = False,
) -> Path:
    t0 = time.time()
    if clip_start is not None:
        clip_start = float(clip_start)
        if not math.isfinite(clip_start) or clip_start < 0:
            raise ValueError("片段开始时间必须是非负有限数值。")
    if clip_end is not None:
        clip_end = float(clip_end)
        if not math.isfinite(clip_end):
            raise ValueError("片段结束时间必须是有限数值。")
        if clip_end <= float(clip_start or 0.0):
            raise ValueError("片段结束时间必须晚于开始时间。")
    if resume:
        log("[恢复] 失败重试：优先复用已下载音频、转写、切句与译文缓存 ...")

    download_cfg = fetch.load_download_config(cfg)
    output_root = Path(cfg["paths"]["output_dir"])

    def apply_clip_meta(meta: dict) -> dict:
        if clip_start is not None:
            meta["clip_start"] = float(clip_start)
        if clip_end is not None:
            meta["clip_end"] = float(clip_end)
        return meta

    if direct_audio:
        log("[1/5] 读取播客单集信息 ...")
        clean_title = (title_override or "").strip() or podcast._single_audio_feed(url)["title"]
        clean_series = (series or "").strip() or "播客"
        meta = apply_clip_meta(
            {
                "source_type": "podcast",
                "series": clean_series,
                "title": clean_title,
                "main": clean_title,
                "url": url,
                "feed_url": (feed_url or "").strip(),
                "guid": (guid or "").strip() or url,
            }
        )
        log(f"  {clean_title}")

        out_dir = fetch.resolve_output_dir(meta, output_root)
        out_dir.mkdir(parents=True, exist_ok=True)

        log("[2/5] 下载音频 ...")
        audio, title, duration = podcast.download_direct_audio(
            url, out_dir, meta, download_cfg=download_cfg
        )
        log(f"  {audio.name}  {audio.stat().st_size / 1e6:.1f} MB")
    else:
        spec = fetch.resolve_source(url, page, download_cfg)

        if spec.kind == "local" and spec.local_path is not None:
            log("[1/5] 读取本地媒体信息 ...")
            meta = apply_clip_meta(fetch.probe_local(spec.local_path, series=series))
            log(f"  {meta['title']}")
            log(f"  时长 {meta['duration'] / 60:.1f} 分钟")

            out_dir = fetch.resolve_output_dir(meta, output_root)
            out_dir.mkdir(parents=True, exist_ok=True)

            log("[2/5] 提取音频 ...")
            audio, title, duration = fetch.prepare_local_audio(
                spec.local_path, out_dir, meta
            )
            log(f"  {audio.name}  {audio.stat().st_size / 1e6:.1f} MB")
        else:
            target_url = spec.url
            log("[1/5] 解析视频信息 ...")
            meta = apply_clip_meta(fetch.probe(target_url, download_cfg=download_cfg))
            if series and series.strip():
                meta["series"] = series.strip()
            log(f"  {meta['title']}")
            log(f"  时长 {meta['duration'] / 60:.1f} 分钟")

            out_dir = fetch.resolve_output_dir(meta, output_root)
            out_dir.mkdir(parents=True, exist_ok=True)

            log("[2/5] 下载音频 ...")
            audio, title, duration = fetch.download_audio(
                target_url,
                out_dir,
                cfg.get("cookies_from_browser", ""),
                download_cfg=download_cfg,
                expected_meta=meta,
            )
            log(f"  {audio.name}  {audio.stat().st_size / 1e6:.1f} MB")

    source_duration = float(duration or 0.0)
    if clip_start is not None or clip_end is not None:
        existing_meta = fetch._read_meta(out_dir)
        clip_matches = (
            fetch._clip_bounds(existing_meta) == fetch._clip_bounds(meta)
            and bool(existing_meta.get("clip_trimmed", True))
        )
        if clip_matches:
            duration = float(existing_meta.get("duration") or duration or 0.0)
            log("  [缓存] 复用已裁剪片段音频")
        else:
            log(f"  裁剪{_clip_label(clip_start, clip_end)} ...")
            audio, duration = fetch.trim_audio(audio, out_dir, clip_start, clip_end)
            for stale in (
                "transcript.json",
                "sentences.json",
                "translated.json",
                "translated.meta.json",
            ):
                stale_path = out_dir / stale
                if stale_path.exists():
                    try:
                        stale_path.unlink()
                    except OSError:
                        pass
            updated_meta = fetch._read_meta(out_dir)
            updated_meta.update(
                {
                    "clip_start": float(clip_start or 0.0),
                    "clip_end": float(clip_end) if clip_end is not None else None,
                    "clip_trimmed": True,
                    "source_duration": source_duration,
                    "duration": float(duration or 0.0),
                }
            )
            fetch._write_meta(out_dir, updated_meta)
            log(f"  {audio.name}  {audio.stat().st_size / 1e6:.1f} MB")
        title = f"{title}（{_clip_label(clip_start, clip_end)}）"

    from core import align, render, segment, transcribe, translate

    log("[3/5] 语音转写（首次运行需下载模型，约 3GB）...")
    transcript_path = out_dir / "transcript.json"
    sents_path = out_dir / "sentences.json"
    preloaded_transcript = transcribe.load_reusable_transcript_cache(
        transcript_path, cfg["whisper"], resume=resume
    )
    transcript_cache_ready = preloaded_transcript is not None
    cached_sentences: list[dict] | None = None
    if transcript_cache_ready and sents_path.exists():
        try:
            parsed_sents = json.loads(sents_path.read_text(encoding="utf-8"))
        except Exception:  # noqa: BLE001
            parsed_sents = None
        if isinstance(parsed_sents, list) and parsed_sents and parsed_sents[0].get("v") == 4:
            cached_sentences = parsed_sents

    pcm = None
    rms = hop = thr = None
    if not (transcript_cache_ready and cached_sentences is not None):
        try:
            if getattr(align.envelope, "__module__", "") == "core.align":
                pcm, rms, hop = align.decode_and_envelope(audio)
            else:
                rms, hop = align.envelope(audio)
            if rms is not None:
                thr = align.speech_threshold(rms)
        except Exception as e:  # noqa: BLE001
            log(f"  [跳过能量分析] {e}")

    transcript_mtime_before = (
        transcript_path.stat().st_mtime_ns if transcript_path.exists() else None
    )
    tr_kwargs: dict = {"resume": resume, "pcm": pcm}
    if preloaded_transcript is not None:
        tr_kwargs["preloaded_cache"] = preloaded_transcript
    tr = transcribe.transcribe(
        audio,
        cfg["whisper"],
        transcript_path,
        rms,
        hop or 0.01,
        thr,
        **tr_kwargs,
    )
    transcript_mtime_after = (
        transcript_path.stat().st_mtime_ns if transcript_path.exists() else None
    )
    transcript_reused = (
        transcript_mtime_before is not None
        and transcript_mtime_before == transcript_mtime_after
    )

    log("[4/5] 切句 ...")
    sentences: list[dict] | None = None
    if transcript_reused and cached_sentences is not None:
        sentences = cached_sentences
        log(f"  [缓存] 复用 {len(sentences)} 句")
    elif transcript_reused and sents_path.exists():
        try:
            cached = json.loads(sents_path.read_text(encoding="utf-8"))
        except Exception:  # noqa: BLE001
            cached = None
        if isinstance(cached, list) and cached and cached[0].get("v") == 4:
            sentences = cached
            log(f"  [缓存] 复用 {len(sentences)} 句")

    if sentences is None:
        sentences = segment.build_sentences(
            tr["segments"], cfg["segment"], rms, hop or 0.01, thr
        )
        if rms is not None:
            moved = align.refine_sentence_edges(sentences, rms, hop or 0.01, thr)
            log(f"  句界按音频能量精修：{moved} 处")
        segment.apply_pads(sentences, cfg["segment"], rms=rms, hop=hop or 0.01)

        atomic_write_json(sents_path, sentences, indent=1)
        avg = (
            sum(s["end"] - s["start"] for s in sentences) / len(sentences)
            if sentences
            else 0
        )
        log(f"  {len(sentences)} 句，平均 {avg:.1f} 秒/句")

    if skip_translate:
        for s in sentences:
            s.setdefault("zh", "")
        log("[5/5] 已跳过翻译")
    else:
        log("[5/5] 翻译 ...")
        sentences = translate.translate(
            sentences,
            cfg["deepseek"],
            out_dir / "translated.json",
            download_cfg=download_cfg,
            resume=resume,
        )

    log("生成文件 ...")
    html = render.render_html(
        sentences, title, audio.name, out_dir / "index.html", duration
    )
    render.write_srt(sentences, out_dir / "双语.srt", bilingual=True)
    render.write_srt(sentences, out_dir / "英文.srt", bilingual=False)

    if phone:
        ph = render.render_phone(
            sentences, title, audio, out_dir / "手机版.html", duration
        )
        log(f"  手机版：{ph.name}  {ph.stat().st_size / 1e6:.1f} MB（单个文件，含音频）")

    log(f"输出目录：{out_dir}")
    log(f"总耗时：{(time.time() - t0) / 60:.1f} 分钟")
    return html


WORKER_EVENT_PREFIX = "__BILISUB_WORKER_EVENT__ "
_WORKER_ENV_KEYS = frozenset(
    {
        "ENGLISH_LEARN_CONFIG_PATH",
        "DEEPSEEK_API_KEY",
        "ENGLISH_LEARN_PROXY_URL",
        "HTTP_PROXY",
        "HTTPS_PROXY",
        "ALL_PROXY",
        "NO_PROXY",
        "http_proxy",
        "https_proxy",
        "all_proxy",
        "no_proxy",
        "HF_ENDPOINT",
    }
)


def _emit_worker_event(payload: dict) -> None:
    sys.stdout.flush()
    sys.stderr.flush()
    print(
        f"{WORKER_EVENT_PREFIX}{json.dumps(payload, ensure_ascii=False)}",
        flush=True,
    )


def _apply_worker_env(env_patch: dict | None) -> None:
    if not isinstance(env_patch, dict):
        return
    for key in _WORKER_ENV_KEYS:
        if key not in env_patch:
            continue
        val = env_patch.get(key)
        if val is None or str(val) == "":
            os.environ.pop(key, None)
        else:
            os.environ[key] = str(val)
    os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")


def run_worker(idle_timeout: float = 300.0) -> int:
    """常驻热启动 Worker：通过 stdin JSON-Line 串行执行精听管线，复用 Whisper 模型。"""
    from core import transcribe

    transcribe.set_model_cache_enabled(True)
    cmd_queue: queue.Queue[str | None] = queue.Queue()

    def _stdin_reader() -> None:
        try:
            for line in sys.stdin:
                cmd_queue.put(line)
        except Exception:  # noqa: BLE001
            pass
        finally:
            cmd_queue.put(None)

    reader = threading.Thread(target=_stdin_reader, daemon=True)
    reader.start()

    try:
        _emit_worker_event({"event": "ready", "pid": os.getpid()})
        timeout = float(idle_timeout) if idle_timeout and idle_timeout > 0 else None
        while True:
            try:
                raw = cmd_queue.get(timeout=timeout)
            except queue.Empty:
                transcribe.unload_cached_model()
                _emit_worker_event({"event": "idle_exit"})
                return 0

            if raw is None:
                return 0
            text = raw.strip()
            if not text:
                continue

            try:
                req = json.loads(text)
            except ValueError as err:
                _emit_worker_event(
                    {"event": "error", "error": f"无效的 Worker 指令：{err}"}
                )
                continue

            if not isinstance(req, dict):
                _emit_worker_event(
                    {"event": "error", "error": "Worker 指令必须是 JSON 对象"}
                )
                continue

            cmd = str(req.get("cmd") or "").strip().lower()
            if cmd == "shutdown":
                transcribe.unload_cached_model()
                _emit_worker_event({"event": "shutdown"})
                return 0
            if cmd == "unload":
                unloaded = transcribe.unload_cached_model()
                _emit_worker_event({"event": "unloaded", "unloaded": unloaded})
                continue
            if cmd == "ping":
                _emit_worker_event(
                    {
                        "event": "pong",
                        "model_loaded": transcribe.has_cached_model(),
                    }
                )
                continue
            if cmd != "run":
                _emit_worker_event(
                    {"event": "error", "error": f"未知 Worker 指令：{cmd}"}
                )
                continue

            task_id = str(req.get("id") or "")
            _emit_worker_event({"event": "started", "id": task_id})
            try:
                fetch.cleanup_stale_temp_cookie_files()
                _apply_worker_env(req.get("env"))
                cfg = load_config()
                model_override = (req.get("model") or "").strip()
                if model_override:
                    cfg["whisper"]["model"] = model_override
                url = str(req.get("url") or "").strip()
                if not url:
                    raise ValueError("缺少视频链接或本地文件路径。")
                run_pipeline(
                    url,
                    cfg,
                    page=req.get("page"),
                    skip_translate=bool(req.get("skip_translate", False)),
                    log=lambda m: print(m, flush=True),
                    phone=bool(req.get("phone", False)),
                    series=req.get("series"),
                    direct_audio=bool(req.get("direct_audio", False)),
                    title_override=req.get("title"),
                    feed_url=req.get("feed_url"),
                    guid=req.get("guid"),
                    clip_start=req.get("start"),
                    clip_end=req.get("end"),
                    resume=bool(req.get("resume", False)),
                )
                _emit_worker_event({"event": "done", "id": task_id, "ok": True})
            except Exception as err:  # noqa: BLE001
                msg = fetch.format_fetch_error(err)
                print(f"\n[失败] {msg}", flush=True)
                _emit_worker_event(
                    {"event": "done", "id": task_id, "ok": False, "error": msg}
                )
    finally:
        transcribe.unload_cached_model()
        transcribe.set_model_cache_enabled(False)


def main() -> int:
    fetch.cleanup_stale_temp_cookie_files()
    ap = argparse.ArgumentParser(description="多平台视频或本地音视频转双语精听材料")
    ap.add_argument("url", nargs="?", help="视频链接、分享文案或本地音视频路径")
    ap.add_argument("-p", "--page", type=int, help="分P序号（B站多P视频）")
    ap.add_argument("--series", help="自定义归类系列名（默认按来源自动归类）")
    ap.add_argument("--title", help="自定义单集标题（配合 --direct-audio 使用）")
    ap.add_argument("--direct-audio", action="store_true", help="输入为纯音频直链，跳过 yt-dlp 直接下载")
    ap.add_argument("--feed-url", help="播客 RSS 源地址（写入 meta.json）")
    ap.add_argument("--guid", help="播客单集唯一标识（写入 meta.json）")
    ap.add_argument("--start", type=float, help="片段开始时间（秒），默认 0")
    ap.add_argument("--end", type=float, help="片段结束时间（秒），默认到音频结尾")
    ap.add_argument("--resume", action="store_true", help="失败重试时优先复用已有生成缓存")
    ap.add_argument("--podcast-search", help="搜索全网英文播客并输出 JSON")
    ap.add_argument(
        "--podcast-search-fast",
        action="store_true",
        help="仅返回播客搜索基础结果，简介与中文译名随后单独补充",
    )
    ap.add_argument("--podcast-enrich", metavar="JSON", help="为播客搜索结果补充简介与中文译名")
    ap.add_argument("--podcast-feed", help="解析播客 RSS / Apple Podcasts 链接并输出 JSON")
    ap.add_argument("--podcast-etag", help="播客 RSS 条件请求 ETag（用于 304 复用）")
    ap.add_argument(
        "--podcast-last-modified",
        help="播客 RSS 条件请求 Last-Modified（用于 304 复用）",
    )
    ap.add_argument("--list-episodes", help="探测链接的分集列表并输出 JSON")
    ap.add_argument("--no-open", action="store_true", help="不自动打开浏览器")
    ap.add_argument("--skip-translate", action="store_true", help="跳过翻译")
    ap.add_argument("--phone", action="store_true", help="额外生成含音频的单文件手机版")
    ap.add_argument("--model", help="覆盖 Whisper 模型，如 medium / large-v3")
    ap.add_argument(
        "--worker",
        action="store_true",
        help="以常驻热启动 Worker 模式运行，跨任务复用已加载的 Whisper 模型",
    )
    ap.add_argument(
        "--idle-timeout",
        type=float,
        default=300.0,
        help="Worker 空闲超时秒数（默认 300 秒，超时后自动释放模型并退出）",
    )
    args = ap.parse_args()

    if args.worker:
        return run_worker(idle_timeout=args.idle_timeout)

    is_json_subcommand = any(
        x is not None
        for x in (
            args.podcast_search,
            args.podcast_enrich,
            args.podcast_feed,
            args.list_episodes,
        )
    )
    try:
        cfg = load_config()
        download_cfg = fetch.load_download_config(cfg)
    except Exception as e:  # noqa: BLE001
        if is_json_subcommand:
            print(json.dumps({"ok": False, "error": fetch.format_fetch_error(e)}, ensure_ascii=False))
            return 1
        print(f"\n[失败] 无法读取配置文件：{fetch.format_fetch_error(e)}")
        return 1

    if args.podcast_search is not None:
        try:
            payload = podcast.search_podcast_catalog(
                args.podcast_search,
                download_cfg=download_cfg,
                llm_cfg=cfg.get("deepseek"),
                enrich_descriptions=not args.podcast_search_fast,
                translate_titles=not args.podcast_search_fast,
            )
            print(json.dumps({"ok": True, **payload}, ensure_ascii=False))
            return 0
        except Exception as e:  # noqa: BLE001
            print(json.dumps({"ok": False, "error": fetch.format_fetch_error(e)}, ensure_ascii=False))
            return 1

    if args.podcast_enrich is not None:
        try:
            raw_enrich = sys.stdin.read() if args.podcast_enrich == "-" else args.podcast_enrich
            payload = json.loads(raw_enrich)
            if not isinstance(payload, dict):
                raise ValueError("播客搜索结果格式异常。")
            payload = podcast.enrich_podcast_catalog(
                payload,
                download_cfg=download_cfg,
                llm_cfg=cfg.get("deepseek"),
            )
            print(json.dumps({"ok": True, **payload}, ensure_ascii=False))
            return 0
        except Exception as e:  # noqa: BLE001
            print(json.dumps({"ok": False, "error": fetch.format_fetch_error(e)}, ensure_ascii=False))
            return 1

    if args.podcast_feed is not None:
        try:
            feed = podcast.resolve_podcast_input(
                args.podcast_feed,
                download_cfg=download_cfg,
                etag=args.podcast_etag,
                last_modified=args.podcast_last_modified,
            )
            if isinstance(feed, dict) and feed.get("not_modified"):
                print(
                    json.dumps(
                        {
                            "ok": True,
                            "not_modified": True,
                            "etag": feed.get("etag", ""),
                            "last_modified": feed.get("last_modified", ""),
                        },
                        ensure_ascii=False,
                    )
                )
            else:
                print(json.dumps({"ok": True, "feed": feed}, ensure_ascii=False))
            return 0
        except Exception as e:  # noqa: BLE001
            print(json.dumps({"ok": False, "error": fetch.format_fetch_error(e)}, ensure_ascii=False))
            return 1

    if args.list_episodes is not None:
        try:
            res = fetch.list_episodes(args.list_episodes, download_cfg=download_cfg)
            print(json.dumps(res, ensure_ascii=False))
            return 0
        except Exception as e:  # noqa: BLE001
            print(json.dumps({"ok": False, "error": fetch.format_fetch_error(e)}, ensure_ascii=False))
            return 1

    if args.model:
        cfg["whisper"]["model"] = args.model

    url = (args.url or "").strip()
    if not url:
        cb = clipboard_text()
        if fetch.extract_url(cb):
            url = cb
            print(f"从剪贴板读取：{url}")
        else:
            url = input("粘贴视频链接或本地文件路径：").strip()
    if not url:
        print("没有拿到链接或文件，退出。")
        return 1

    try:
        html = run_pipeline(
            url,
            cfg,
            args.page,
            args.skip_translate,
            log=lambda m: print(m),
            phone=args.phone,
            series=args.series,
            direct_audio=args.direct_audio,
            title_override=args.title,
            feed_url=args.feed_url,
            guid=args.guid,
            clip_start=args.start,
            clip_end=args.end,
            resume=args.resume,
        )
    except Exception as e:  # noqa: BLE001
        print(f"\n[失败] {fetch.format_fetch_error(e)}")
        return 1

    if not args.no_open:
        webbrowser.open(html.as_uri())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
