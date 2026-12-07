"""用已下载的音频重建某一集的全部产物（跳过抓取），改切句逻辑后不必重新下载。

用法：
    python tools/rebuild.py "output/某个合集/Episode 1"
"""
from __future__ import annotations

import json
import os
import sys
import time
from pathlib import Path

os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

if hasattr(sys.stdout, "reconfigure"):
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:  # noqa: BLE001
        pass

from core import align, render, segment, transcribe, translate  # noqa: E402


def main() -> int:
    if len(sys.argv) < 2:
        print("用法：python tools/rebuild.py <剧集目录>")
        return 1

    ep = Path(sys.argv[1])
    if not ep.is_absolute():
        ep = ROOT / ep
    audio = ep / "audio.m4a"
    if not audio.exists():
        print(f"找不到音频：{audio}")
        return 1

    cfg = json.loads((ROOT / "config.json").read_text(encoding="utf-8"))
    cfg["deepseek"]["api_key"] = (
        os.environ.get("DEEPSEEK_API_KEY") or cfg["deepseek"].get("api_key", "")
    )
    title = ep.parent.name

    t0 = time.time()
    rms, hop = align.envelope(audio)
    thr = align.speech_threshold(rms)
    print(f"  能量阈值 {thr:.4f}")

    tr = transcribe.transcribe(audio, cfg["whisper"], ep / "transcript.json", rms, hop, thr)

    sentences = segment.build_sentences(tr["segments"], cfg["segment"], rms, hop, thr)
    moved = align.refine_sentence_edges(sentences, rms, hop, thr)
    print(f"  切出 {len(sentences)} 句，能量精修 {moved} 处")
    segment.apply_pads(sentences, cfg["segment"], rms=rms, hop=hop)

    sentences = translate.translate(sentences, cfg["deepseek"], ep / "translated.json")
    (ep / "sentences.json").write_text(
        json.dumps(sentences, ensure_ascii=False, indent=1), encoding="utf-8"
    )

    render.render_html(sentences, title, audio.name, ep / "index.html", tr["duration"])
    render.write_srt(sentences, ep / "双语.srt", bilingual=True)
    render.write_srt(sentences, ep / "英文.srt", bilingual=False)
    render.render_phone(sentences, title, audio, ep / "手机版.html", tr["duration"])
    print(f"  完成，用时 {(time.time() - t0) / 60:.1f} 分钟")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
