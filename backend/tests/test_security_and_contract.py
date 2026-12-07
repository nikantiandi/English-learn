from __future__ import annotations

import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import main as bilisub_main
from core import fetch, podcast, render, translate


class TestBackendSecurityAndContract(unittest.TestCase):
    def test_render_html_prevents_chained_placeholder_xss_and_escapes_single_quotes(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            out_html = Path(tmp) / "index.html"
            sentences = [
                {
                    "index": 1,
                    "start": 0.0,
                    "end": 1.5,
                    "text": "It's <safe> & __TITLE__.",
                    "zh": "这是安全的。",
                }
            ]
            malicious_title = "Show __ROWS__ __AUDIO__ 'alert(1)' <script>"
            render.render_html(sentences, malicious_title, "audio.m4a", out_html, 1.5)
            html_text = out_html.read_text(encoding="utf-8")

            self.assertIn("Content-Security-Policy", html_text)
            # 标题中的 __ROWS__ 不应触发二次替换注入原始 HTML 片段
            self.assertIn(
                "<title>Show __ROWS__ __AUDIO__ &#x27;alert(1)&#x27; &lt;script&gt;</title>",
                html_text,
            )
            self.assertIn("It&#x27;s &lt;safe&gt; &amp; __TITLE__.", html_text)
            self.assertEqual(html_text.count('<div class="line"'), 1)

    def test_resolve_proxy_always_bypasses_localhost(self) -> None:
        custom_cfg = {
            "proxy_mode": "custom",
            "proxy_url": "socks5://user:pass@127.0.0.1:7890",
            "bypass_cn_direct": False,
        }
        self.assertEqual(fetch.resolve_proxy("http://127.0.0.1:11434/v1/chat/completions", custom_cfg), "")
        self.assertEqual(fetch.resolve_proxy("http://localhost:1234/v1/chat/completions", custom_cfg), "")
        self.assertEqual(fetch.resolve_proxy("http://[::1]:8000/v1/chat/completions", custom_cfg), "")
        self.assertEqual(
            fetch.resolve_proxy("https://api.openai.com/v1/chat/completions", custom_cfg),
            "socks5://user:pass@127.0.0.1:7890",
        )

    def test_http_post_json_uses_yt_dlp_for_socks5_when_pysocks_missing(self) -> None:
        captured: dict = {}

        class FakeResp:
            status = 200

            def read(self) -> bytes:
                return b'{"choices":[{"message":{"content":"1. ok"}}]}'

            def close(self) -> None:
                captured["resp_closed"] = True

        class FakeYdl:
            def __init__(self, opts: dict) -> None:
                captured["opts"] = opts

            def urlopen(self, req) -> FakeResp:
                captured["url"] = req.url
                captured["data"] = req.data
                return FakeResp()

            def close(self) -> None:
                captured["ydl_closed"] = True

        with (
            mock.patch.object(fetch, "_has_pysocks", return_value=False),
            mock.patch("yt_dlp.YoutubeDL", FakeYdl),
        ):
            resp = fetch.http_post_json(
                "https://api.openai.com/v1/chat/completions",
                {"model": "gpt-4o-mini"},
                headers={"Authorization": "Bearer secret"},
                download_cfg={
                    "proxy_mode": "custom",
                    "proxy_url": "socks5h://127.0.0.1:7890",
                    "bypass_cn_direct": True,
                },
                timeout=15,
            )

        self.assertEqual(resp.status_code, 200)
        self.assertEqual(captured["opts"]["proxy"], "socks5h://127.0.0.1:7890")
        self.assertEqual(captured["url"], "https://api.openai.com/v1/chat/completions")
        self.assertTrue(captured.get("resp_closed"))
        self.assertTrue(captured.get("ydl_closed"))

    def test_merged_cookie_files_are_unique_and_cleaned_up(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            c1 = base / "a.txt"
            c2 = base / "b.txt"
            c1.write_text("# Netscape HTTP Cookie File\n.youtube.com\tTRUE\t/\tTRUE\t0\tA\t1\n", encoding="utf-8")
            c2.write_text("# Netscape HTTP Cookie File\n.bilibili.com\tTRUE\t/\tTRUE\t0\tB\t2\n", encoding="utf-8")
            cfg = {"cookie_mode": "file", "cookie_files": [str(c1), str(c2)]}

            opts1 = fetch.build_ydl_opts("https://www.youtube.com/watch?v=1", cfg)
            opts2 = fetch.build_ydl_opts("https://www.youtube.com/watch?v=2", cfg)
            p1 = Path(opts1["cookiefile"])
            p2 = Path(opts2["cookiefile"])
            try:
                self.assertNotEqual(p1, p2)
                self.assertTrue(p1.exists())
                self.assertTrue(p2.exists())
            finally:
                fetch.cleanup_ydl_opts(opts1)
                fetch.cleanup_ydl_opts(opts2)

            self.assertFalse(p1.exists())
            self.assertFalse(p2.exists())
            # 原始文件不应被删除
            self.assertTrue(c1.exists())
            self.assertTrue(c2.exists())

    def test_podcast_rejects_unsafe_schemes_xml_doctype_and_oversized_audio(self) -> None:
        with self.assertRaises(ValueError):
            podcast.fetch_feed("file:///C:/Windows/win.ini")

        with self.assertRaises(ValueError):
            podcast.parse_feed_xml(
                '<?xml version="1.0"?><!DOCTYPE rss [<!ENTITY xxe "boom">]><rss><channel><title>T</title></channel></rss>',
                "https://example.com/feed.xml",
            )

        with tempfile.TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "ep"

            class OversizedResp(podcast._HttpResponse):
                pass

            def fake_get(url, download_cfg=None, timeout=60, stream=True):
                return podcast._HttpResponse(
                    url=url,
                    status_code=200,
                    headers={"content-type": "audio/mpeg"},
                    _iter_chunks_fn=lambda _: iter([b"x" * 600, b"y" * 600]),
                )

            with self.assertRaises(RuntimeError) as ctx:
                podcast.download_direct_audio(
                    "https://cdn.example.com/live.mp3",
                    out_dir,
                    {"title": "Live"},
                    http_get=fake_get,
                    max_bytes=1024,
                )
            self.assertIn("大小限制", str(ctx.exception))
            self.assertFalse((out_dir / "audio.mp3.part").exists())

    def test_podcast_llm_normalizes_chat_completions_url_and_uses_download_cfg(self) -> None:
        captured: dict = {}

        def fake_post(url, payload, *, headers=None, download_cfg=None, timeout=60):
            captured["url"] = url
            captured["download_cfg"] = download_cfg
            return fetch.HttpPostResponse(
                status_code=200,
                text=json.dumps({"choices": [{"message": {"content": "sleep science"}}]}),
            )

        dl_cfg = {"proxy_mode": "none", "bypass_cn_direct": True}
        with mock.patch.object(fetch, "http_post_json", side_effect=fake_post):
            terms = podcast.translate_query_to_english(
                "睡眠",
                llm_cfg={
                    "base_url": "https://api.deepseek.com/v1/chat/completions",
                    "api_key": "sk-test",
                    "model": "deepseek-chat",
                },
                download_cfg=dl_cfg,
            )
        self.assertEqual(terms, ["sleep science"])
        self.assertEqual(captured["url"], "https://api.deepseek.com/v1/chat/completions")
        self.assertEqual(captured["download_cfg"], dl_cfg)

    def test_main_podcast_enrich_supports_stdin_dash(self) -> None:
        sample = {"query": "tech", "results": [], "episodes": []}
        fake_stdout = io.StringIO()
        with (
            mock.patch.object(sys, "argv", ["main.py", "--podcast-enrich=-"]),
            mock.patch.object(sys, "stdin", io.StringIO(json.dumps(sample))),
            mock.patch.object(sys, "stdout", fake_stdout),
            mock.patch.object(
                bilisub_main,
                "load_config",
                return_value={"deepseek": {}, "download": {"proxy_mode": "none"}},
            ),
            mock.patch.object(
                podcast,
                "enrich_podcast_catalog",
                return_value={"query": "tech", "results": [], "episodes": []},
            ) as enrich_mock,
        ):
            code = bilisub_main.main()

        self.assertEqual(code, 0)
        enrich_mock.assert_called_once()
        out = json.loads(fake_stdout.getvalue().strip())
        self.assertTrue(out["ok"])
        self.assertEqual(out["query"], "tech")


if __name__ == "__main__":
    unittest.main()
