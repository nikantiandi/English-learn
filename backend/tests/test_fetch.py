from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from core import fetch


class TestFetchSourceAndNetwork(unittest.TestCase):
    def test_load_download_config_defaults_and_legacy_fallback(self) -> None:
        default_cfg = fetch.load_download_config({})
        self.assertEqual(default_cfg["proxy_mode"], "system")
        self.assertEqual(default_cfg["proxy_url"], "")
        self.assertTrue(default_cfg["bypass_cn_direct"])
        self.assertEqual(default_cfg["cookie_mode"], "none")
        self.assertEqual(default_cfg["cookie_browser"], "edge")
        self.assertEqual(default_cfg["cookie_file"], "")

        legacy_cfg = fetch.load_download_config({"cookies_from_browser": "firefox"})
        self.assertEqual(legacy_cfg["cookie_mode"], "browser")
        self.assertEqual(legacy_cfg["cookie_browser"], "firefox")

        explicit_cfg = fetch.load_download_config(
            {
                "cookies_from_browser": "firefox",
                "download": {
                    "proxy_mode": "custom",
                    "proxy_url": "http://127.0.0.1:7890",
                    "bypass_cn_direct": False,
                    "cookie_mode": "none",
                },
            }
        )
        self.assertEqual(explicit_cfg["proxy_mode"], "custom")
        self.assertEqual(explicit_cfg["proxy_url"], "http://127.0.0.1:7890")
        self.assertFalse(explicit_cfg["bypass_cn_direct"])
        self.assertEqual(explicit_cfg["cookie_mode"], "none")

    def test_resolve_source_local_file_with_windows_quotes_and_spaces(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            media_dir = Path(tmp) / "英语 材料"
            media_dir.mkdir(parents=True)
            clip = media_dir / "clip 01.mp4"
            clip.write_bytes(b"fake")

            spec = fetch.resolve_source(f'  "{clip}"  ')
            self.assertEqual(spec.kind, "local")
            self.assertEqual(spec.local_path, clip.resolve())
            self.assertFalse(spec.is_bilibili)

        with self.assertRaises(FileNotFoundError) as ctx:
            fetch.resolve_source(r'"D:\definitely_missing_dir_xyz_999\clip.mp4"')
        self.assertIn("找不到本地文件", str(ctx.exception))

    def test_extract_url_from_douyin_and_bilibili_share_text(self) -> None:
        douyin_share = (
            "4.82 复制打开抖音，看看【BBC新闻】 "
            "https://v.douyin.com/iRNBho6u/，打开查看"
        )
        self.assertEqual(
            fetch.extract_url(douyin_share), "https://v.douyin.com/iRNBho6u/"
        )

        bili_share = "【英语播客】 https://b23.tv/abc123）"
        self.assertEqual(fetch.extract_url(bili_share), "https://b23.tv/abc123")

        bare_bv = "看看这个 BV1xx411c7mD 很不错"
        self.assertEqual(
            fetch.extract_url(bare_bv),
            "https://www.bilibili.com/video/BV1xx411c7mD",
        )

    def test_resolve_source_douyin_short_link_and_modal_id(self) -> None:
        seen: list[tuple[str, str | None]] = []

        def fake_redirect(url: str, proxy: str | None) -> str:
            seen.append((url, proxy))
            return "https://www.iesdouyin.com/share/video/7123456789012345678/?region=CN"

        spec = fetch.resolve_source(
            "4.82 复制打开抖音 https://v.douyin.com/iRNBho6u/ 复制此链接",
            download_cfg={
                "proxy_mode": "custom",
                "proxy_url": "http://127.0.0.1:7890",
                "bypass_cn_direct": True,
            },
            redirect_resolver=fake_redirect,
        )
        self.assertEqual(spec.kind, "url")
        self.assertEqual(spec.url, "https://www.douyin.com/video/7123456789012345678")
        self.assertFalse(spec.is_bilibili)
        self.assertEqual(seen, [("https://v.douyin.com/iRNBho6u/", "")])

        modal_spec = fetch.resolve_source(
            "https://www.douyin.com/discover?modal_id=7123456789012345678"
        )
        self.assertEqual(
            modal_spec.url, "https://www.douyin.com/video/7123456789012345678"
        )

        note_spec = fetch.resolve_source(
            "https://www.douyin.com/note/7123456789012345678?foo=bar"
        )
        self.assertEqual(
            note_spec.url, "https://www.douyin.com/video/7123456789012345678"
        )

    def test_resolve_source_bilibili_bv_and_b23_with_page(self) -> None:
        spec = fetch.resolve_source("BV1xx411c7mD", page=3)
        self.assertEqual(spec.kind, "url")
        self.assertEqual(spec.url, "https://www.bilibili.com/video/BV1xx411c7mD?p=3")
        self.assertTrue(spec.is_bilibili)

        short_spec = fetch.resolve_source(
            "https://b23.tv/xyz123",
            page=2,
            redirect_resolver=lambda u, p: "https://www.bilibili.com/video/BV1xx411c7mD?spm_id_from=1",
        )
        self.assertEqual(
            short_spec.url, "https://www.bilibili.com/video/BV1xx411c7mD?p=2"
        )
        self.assertTrue(short_spec.is_bilibili)

    def test_resolve_source_youtube_and_news_preserved(self) -> None:
        yt = fetch.resolve_source(
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ", page=4
        )
        self.assertEqual(yt.url, "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        self.assertFalse(yt.is_bilibili)

        bbc = fetch.resolve_source("https://www.bbc.com/news/videos/c123456789")
        self.assertEqual(bbc.url, "https://www.bbc.com/news/videos/c123456789")
        self.assertFalse(bbc.is_bilibili)

    def test_proxy_matrix_and_cn_direct_bypass(self) -> None:
        custom_bypass = {
            "proxy_mode": "custom",
            "proxy_url": "http://127.0.0.1:7890",
            "bypass_cn_direct": True,
        }
        self.assertEqual(
            fetch.resolve_proxy("https://www.youtube.com/watch?v=1", custom_bypass),
            "http://127.0.0.1:7890",
        )
        self.assertEqual(
            fetch.resolve_proxy("https://www.bilibili.com/video/BV1xx411c7mD", custom_bypass),
            "",
        )
        self.assertEqual(
            fetch.resolve_proxy("https://www.douyin.com/video/7123456789012345678", custom_bypass),
            "",
        )

        custom_no_bypass = {
            "proxy_mode": "custom",
            "proxy_url": "http://127.0.0.1:7890",
            "bypass_cn_direct": False,
        }
        self.assertEqual(
            fetch.resolve_proxy("https://www.douyin.com/video/7123456789012345678", custom_no_bypass),
            "http://127.0.0.1:7890",
        )

        none_mode = {
            "proxy_mode": "none",
            "proxy_url": "http://127.0.0.1:7890",
            "bypass_cn_direct": True,
        }
        self.assertEqual(
            fetch.resolve_proxy("https://www.youtube.com/watch?v=1", none_mode),
            "",
        )

        system_bypass = {
            "proxy_mode": "system",
            "proxy_url": "",
            "bypass_cn_direct": True,
        }
        self.assertEqual(
            fetch.resolve_proxy("https://www.douyin.com/video/7123456789012345678", system_bypass),
            "",
        )

    def test_build_ydl_opts_cookies_and_missing_cookie_file(self) -> None:
        browser_cfg = {
            "proxy_mode": "none",
            "cookie_mode": "browser",
            "cookie_browser": "firefox",
        }
        probe_opts = fetch.build_ydl_opts(
            "https://www.youtube.com/watch?v=abc", browser_cfg, for_download=False
        )
        dl_opts = fetch.build_ydl_opts(
            "https://www.youtube.com/watch?v=abc",
            browser_cfg,
            for_download=True,
            out_dir=Path("D:/tmp_out"),
        )
        self.assertEqual(probe_opts["cookiesfrombrowser"], ("firefox",))
        self.assertEqual(dl_opts["cookiesfrombrowser"], ("firefox",))
        self.assertEqual(probe_opts["proxy"], "")
        self.assertTrue(probe_opts["skip_download"])
        self.assertIn("outtmpl", dl_opts)

        with tempfile.TemporaryDirectory() as tmp:
            cookie_file = Path(tmp) / "cookies.txt"
            cookie_file.write_text("# Netscape HTTP Cookie File\n", encoding="utf-8")
            file_cfg = {
                "proxy_mode": "none",
                "cookie_mode": "file",
                "cookie_file": str(cookie_file),
            }
            opts = fetch.build_ydl_opts("https://www.douyin.com/video/1", file_cfg)
            self.assertEqual(opts["cookiefile"], str(cookie_file))

        missing_cfg = {
            "proxy_mode": "none",
            "cookie_mode": "file",
            "cookie_file": r"D:\missing_cookie_xyz\cookies.txt",
        }
        with self.assertRaises(FileNotFoundError) as ctx:
            fetch.build_ydl_opts("https://www.douyin.com/video/1", missing_cfg)
        self.assertIn("cookies.txt", str(ctx.exception))

    def test_sanitize_sensitive_text_and_format_fetch_error(self) -> None:
        sanitized = fetch.sanitize_sensitive_text(
            "ProxyError: cannot connect to http://alice:secret@127.0.0.1:7890/path"
        )
        self.assertNotIn("secret", sanitized)
        self.assertNotIn("alice", sanitized)
        self.assertIn("http://***@127.0.0.1:7890/path", sanitized)

        dpapi_msg = fetch.format_fetch_error(
            RuntimeError("Failed to decrypt with DPAPI / app-bound encryption")
        )
        self.assertIn("Firefox", dpapi_msg)
        self.assertIn("cookies.txt", dpapi_msg)

        douyin_msg = fetch.format_fetch_error(
            RuntimeError("Fresh cookies (not necessarily logged in) are needed; s_v_web_id")
        )
        self.assertIn("Cookie", douyin_msg)

        yt_bot_msg = fetch.format_fetch_error(
            RuntimeError("Sign in to confirm you're not a bot")
        )
        self.assertIn("Cookie", yt_bot_msg)

        proxy_msg = fetch.format_fetch_error(
            RuntimeError("Unable to connect to proxy http://bob:pw123@127.0.0.1:7890")
        )
        self.assertIn("代理", proxy_msg)
        self.assertNotIn("pw123", proxy_msg)
        self.assertNotIn("bob", proxy_msg)

        timeout_msg = fetch.format_fetch_error(
            RuntimeError("urlopen error [WinError 10060] timed out")
        )
        self.assertIn("代理", timeout_msg)

        drm_msg = fetch.format_fetch_error(
            RuntimeError("This video is DRM protected")
        )
        self.assertIn("DRM", drm_msg)
        self.assertIn("本地", drm_msg)

        unsupported_msg = fetch.format_fetch_error(
            RuntimeError("Unsupported URL: https://example.com/article")
        )
        self.assertIn("暂不支持", unsupported_msg)

    def test_review_fixes_redirect_http_error_punct_platform_and_redaction(self) -> None:
        # Issue 6: corner brackets and curly quotes stripped from share text
        self.assertEqual(
            fetch.extract_url("「https://v.douyin.com/iRNBho6u/」"),
            "https://v.douyin.com/iRNBho6u/",
        )
        self.assertEqual(
            fetch.extract_url("推荐：”https://b23.tv/abc123”"),
            "https://b23.tv/abc123",
        )

        # Issue 6: _expand_redirect preserves resolved URL on HTTPError (e.g., 403/418)
        import io
        import urllib.error
        from unittest import mock

        http_err = urllib.error.HTTPError(
            url="https://www.iesdouyin.com/share/video/7123456789012345678/?foo=1",
            code=403,
            msg="Forbidden",
            hdrs=None,
            fp=io.BytesIO(b""),
        )
        fake_opener = mock.Mock()
        fake_opener.open.side_effect = http_err
        with mock.patch("urllib.request.build_opener", return_value=fake_opener):
            resolved = fetch._expand_redirect("https://v.douyin.com/iRNBho6u/", "")
        self.assertEqual(
            resolved,
            "https://www.iesdouyin.com/share/video/7123456789012345678/?foo=1",
        )

        # Issue 5: domain boundary matching prevents false platform labels
        self.assertEqual(fetch._platform_label("Generic", "https://www.vox.com/video/1"), "vox.com")
        self.assertEqual(fetch._platform_label("Generic", "https://www.adweek.com/tv/1"), "adweek.com")
        self.assertEqual(fetch._platform_label("Generic", "https://www.tested.com/v/1"), "tested.com")
        self.assertEqual(fetch._platform_label("Generic", "https://www.firefox.com/v/1"), "firefox.com")
        self.assertEqual(fetch._platform_label("Twitter", "https://x.com/user/status/1"), "X")
        self.assertEqual(fetch._platform_label("DW", "https://www.dw.com/en/video/1"), "DW")

        # Issue 7: uppercase scheme credentials redacted & ydl logger sanitizes errors
        upper = fetch.sanitize_sensitive_text("HTTP://alice:secret@127.0.0.1:7890")
        self.assertNotIn("secret", upper)
        self.assertNotIn("alice", upper)
        self.assertIn("HTTP://***@127.0.0.1:7890", upper)

        opts = fetch.build_ydl_opts("https://www.youtube.com/watch?v=1", {"proxy_mode": "none"})
        self.assertIn("logger", opts)

        # Issue 4: local file paths containing "proxy" or "drm" must NOT be misclassified
        local_proxy_err = fetch.format_fetch_error(
            FileNotFoundError(r"找不到本地文件：D:\proxy\drm_clip.mp4")
        )
        self.assertIn("找不到本地文件", local_proxy_err)
        self.assertNotIn("代理连接失败", local_proxy_err)
        self.assertNotIn("版权加密", local_proxy_err)

        multiline_err = fetch.format_fetch_error(RuntimeError("line1\nline2"))
        self.assertNotIn("\n", multiline_err)

        missing_browser_err = fetch.format_fetch_error(
            RuntimeError(
                r"ERROR: could not find firefox cookies database in 'C:\Users\weixi\AppData\Roaming\Mozilla\Firefox\Profiles'"
            )
        )
        self.assertIn("未找到", missing_browser_err)
        self.assertIn("cookies.txt", missing_browser_err)

    def test_multiple_cookie_files_merge_and_douyin_403_message(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            c1 = base / "youtube_cookies.txt"
            c2 = base / "bilibili_cookies.txt"
            c1.write_text(
                "# Netscape HTTP Cookie File\n"
                ".youtube.com\tTRUE\t/\tTRUE\t2147483647\tSID\tyt_val\n",
                encoding="utf-8",
            )
            c2.write_text(
                "# Netscape HTTP Cookie File\n"
                ".bilibili.com\tTRUE\t/\tTRUE\t2147483647\tSESSDATA\tbili_val\n",
                encoding="utf-8",
            )

            dl_cfg = fetch.load_download_config(
                {
                    "download": {
                        "proxy_mode": "none",
                        "cookie_mode": "file",
                        "cookie_files": [str(c1), str(c2)],
                    }
                }
            )
            self.assertEqual(dl_cfg["cookie_files"], [str(c1), str(c2)])

            opts = fetch.build_ydl_opts("https://www.youtube.com/watch?v=1", dl_cfg)
            merged_path = Path(opts["cookiefile"])
            self.assertTrue(merged_path.is_file())
            content = merged_path.read_text(encoding="utf-8")
            self.assertTrue(content.startswith("# Netscape HTTP Cookie File"))
            self.assertIn(".youtube.com\tTRUE\t/\tTRUE\t2147483647\tSID\tyt_val", content)
            self.assertIn(".bilibili.com\tTRUE\t/\tTRUE\t2147483647\tSESSDATA\tbili_val", content)

        douyin_err = fetch.format_fetch_error(
            RuntimeError(
                "ERROR: [Douyin] 7701304296607976745: Fresh cookies (not necessarily logged in) are needed"
            )
        )
        self.assertIn("抖音", douyin_err)
        self.assertIn("反爬", douyin_err)
        self.assertIn("本地", douyin_err)

    def test_build_ydl_opts_enables_detected_js_runtime_and_format_error_msg(self) -> None:
        from unittest import mock

        def fake_which(name: str):
            if name == "node":
                return r"D:\Node.js\node.EXE"
            if name == "ffmpeg":
                return r"C:\bin\ffmpeg.exe"
            return None

        with mock.patch("shutil.which", side_effect=fake_which):
            opts = fetch.build_ydl_opts(
                "https://www.youtube.com/watch?v=YoBc3zII7lg",
                {"proxy_mode": "none"},
            )
        self.assertIn("js_runtimes", opts)
        self.assertEqual(opts["js_runtimes"]["node"], {"path": r"D:\Node.js\node.EXE"})
        self.assertIn("ejs:github", opts["remote_components"])

        fmt_err = fetch.format_fetch_error(
            RuntimeError(
                "ERROR: [youtube] YoBc3zII7lg: Requested format is not available. Use --list-formats"
            )
        )
        self.assertIn("YouTube", fmt_err)
        self.assertIn("cookies.txt", fmt_err)

    def test_out_dir_for_preserves_clip_suffix_on_long_titles(self) -> None:
        long_title = "A" * 80
        out = fetch.out_dir_for(
            {
                "source_type": "podcast",
                "series": "Daily News",
                "title": long_title,
                "clip_start": 65,
                "clip_end": 190,
            },
            Path("output"),
        )
        self.assertLessEqual(len(out.name), 60)
        self.assertTrue(out.name.endswith("（片段 01_05-03_10）"), out.name)

    def test_probe_source_resolves_youtu_be_playlist_relative_ids(self) -> None:
        class FakeYDL:
            def __init__(self, opts):
                self.opts = opts

            def __enter__(self):
                return self

            def __exit__(self, exc_type, exc, tb):
                return False

            def extract_info(self, url, download=False):
                return {
                    "title": "Sample List",
                    "entries": [
                        {"title": "One", "url": "abc123XYZ01", "duration": 60},
                        {"title": "Two", "url": "/watch?v=def456UVW02", "duration": 90},
                    ],
                }

        res = fetch.list_episodes(
            "https://youtu.be/abc123XYZ01?list=PL12345",
            download_cfg={"proxy_mode": "none"},
            ydl_factory=FakeYDL,
        )
        self.assertEqual(res["kind"], "playlist")
        self.assertEqual(
            res["episodes"][0]["url"],
            "https://www.youtube.com/watch?v=abc123XYZ01",
        )
        self.assertEqual(
            res["episodes"][1]["url"],
            "https://youtu.be/watch?v=def456UVW02",
        )


if __name__ == "__main__":
    unittest.main()
