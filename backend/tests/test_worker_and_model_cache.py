from __future__ import annotations

import io
import json
import os
import subprocess
import sys
import types
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import main as bilisub_main
from core import transcribe


class TestWhisperModelCache(unittest.TestCase):
    def tearDown(self) -> None:
        transcribe.set_model_cache_enabled(False)

    def test_model_cache_reuses_same_config_and_reloads_on_change(self) -> None:
        created: list[dict] = []

        class FakeWhisperModel:
            def __init__(self, model_ref: str, **kwargs):
                created.append({"model_ref": model_ref, **kwargs})

        fake_module = types.SimpleNamespace(WhisperModel=FakeWhisperModel)
        cfg_a = {
            "model": "small",
            "device": "cpu",
            "compute_type": "int8",
            "download_root": "models",
        }
        cfg_b = {
            "model": "medium",
            "device": "cpu",
            "compute_type": "int8",
            "download_root": "models",
        }
        with (
            mock.patch.dict(sys.modules, {"faster_whisper": fake_module}),
            mock.patch.object(transcribe, "_patch_av"),
            mock.patch.object(transcribe, "_prepare_cuda"),
        ):
            transcribe.set_model_cache_enabled(True)
            m1 = transcribe._load_model(cfg_a)
            m2 = transcribe._load_model(cfg_a)
            self.assertIs(m1, m2)
            self.assertEqual(len(created), 1)
            self.assertTrue(transcribe.has_cached_model())

            m3 = transcribe._load_model(cfg_b)
            self.assertIsNot(m1, m3)
            self.assertEqual(len(created), 2)

            self.assertTrue(transcribe.unload_cached_model())
            self.assertFalse(transcribe.has_cached_model())
            self.assertFalse(transcribe.unload_cached_model())


class TestPersistentWorker(unittest.TestCase):
    def test_worker_handles_multiple_tasks_and_env_updates(self) -> None:
        commands = [
            json.dumps({"cmd": "ping"}),
            json.dumps(
                {
                    "cmd": "run",
                    "id": "t1",
                    "url": "https://example.com/1",
                    "skip_translate": False,
                    "phone": True,
                    "env": {
                        "DEEPSEEK_API_KEY": "sk-first",
                        "ENGLISH_LEARN_PROXY_URL": "http://127.0.0.1:7890",
                    },
                }
            ),
            json.dumps(
                {
                    "cmd": "run",
                    "id": "t2",
                    "url": "https://example.com/2",
                    "skip_translate": True,
                    "phone": False,
                    "env": {
                        "DEEPSEEK_API_KEY": "",
                        "ENGLISH_LEARN_PROXY_URL": "",
                    },
                }
            ),
            json.dumps({"cmd": "shutdown"}),
        ]
        seen_calls: list[dict] = []

        def fake_run_pipeline(url: str, cfg: dict, *args, **kwargs):
            seen_calls.append(
                {
                    "url": url,
                    "api_key": os.environ.get("DEEPSEEK_API_KEY"),
                    "proxy": os.environ.get("ENGLISH_LEARN_PROXY_URL"),
                    "skip_translate": kwargs.get("skip_translate"),
                    "phone": kwargs.get("phone"),
                }
            )
            if url.endswith("/2"):
                raise RuntimeError("simulated task failure")
            return Path("out/index.html")

        fake_stdin = io.StringIO("\n".join(commands) + "\n")
        fake_stdout = io.StringIO()
        saved_env = {
            k: os.environ.get(k)
            for k in ("DEEPSEEK_API_KEY", "ENGLISH_LEARN_PROXY_URL")
        }
        try:
            with (
                mock.patch.object(sys, "stdin", fake_stdin),
                mock.patch.object(sys, "stdout", fake_stdout),
                mock.patch.object(
                    bilisub_main,
                    "load_config",
                    return_value={"whisper": {"model": "large-v3"}},
                ),
                mock.patch.object(
                    bilisub_main, "run_pipeline", side_effect=fake_run_pipeline
                ),
            ):
                code = bilisub_main.run_worker(idle_timeout=5.0)
        finally:
            for k, v in saved_env.items():
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v

        self.assertEqual(code, 0)
        self.assertEqual(len(seen_calls), 2)
        self.assertEqual(seen_calls[0]["api_key"], "sk-first")
        self.assertEqual(seen_calls[0]["proxy"], "http://127.0.0.1:7890")
        self.assertIsNone(seen_calls[1]["api_key"])
        self.assertIsNone(seen_calls[1]["proxy"])

        events = [
            json.loads(line[len(bilisub_main.WORKER_EVENT_PREFIX) :])
            for line in fake_stdout.getvalue().splitlines()
            if line.startswith(bilisub_main.WORKER_EVENT_PREFIX)
        ]
        event_names = [ev["event"] for ev in events]
        self.assertEqual(
            event_names,
            ["ready", "pong", "started", "done", "started", "done", "shutdown"],
        )
        done_events = [ev for ev in events if ev["event"] == "done"]
        self.assertEqual(done_events[0], {"event": "done", "id": "t1", "ok": True})
        self.assertFalse(done_events[1]["ok"])
        self.assertEqual(done_events[1]["id"], "t2")
        self.assertIn("simulated task failure", done_events[1]["error"])

    def test_worker_subprocess_idle_timeout_exits_cleanly(self) -> None:
        proc = subprocess.Popen(
            [
                sys.executable,
                "-u",
                str(ROOT / "main.py"),
                "--worker",
                "--idle-timeout=0.35",
            ],
            cwd=str(ROOT),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        try:
            # 保持 stdin 打开以触发真正的空闲超时退出（而非 EOF 退出）。
            proc.wait(timeout=10)
            stdout = proc.stdout.read() if proc.stdout else ""
            stderr = proc.stderr.read() if proc.stderr else ""
        finally:
            if proc.stdin:
                proc.stdin.close()
            if proc.stdout:
                proc.stdout.close()
            if proc.stderr:
                proc.stderr.close()
            if proc.poll() is None:
                proc.kill()
        self.assertEqual(proc.returncode, 0, msg=stderr)
        events = [
            json.loads(line[len(bilisub_main.WORKER_EVENT_PREFIX) :])
            for line in stdout.splitlines()
            if line.startswith(bilisub_main.WORKER_EVENT_PREFIX)
        ]
        self.assertEqual([ev["event"] for ev in events], ["ready", "idle_exit"])

    def test_worker_subprocess_exits_when_stdin_closed(self) -> None:
        proc = subprocess.Popen(
            [
                sys.executable,
                "-u",
                str(ROOT / "main.py"),
                "--worker",
                "--idle-timeout=30",
            ],
            cwd=str(ROOT),
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        try:
            stdout, stderr = proc.communicate(timeout=10)
        finally:
            if proc.poll() is None:
                proc.kill()
        self.assertEqual(proc.returncode, 0, msg=stderr)
        events = [
            json.loads(line[len(bilisub_main.WORKER_EVENT_PREFIX) :])
            for line in stdout.splitlines()
            if line.startswith(bilisub_main.WORKER_EVENT_PREFIX)
        ]
        self.assertEqual([ev["event"] for ev in events], ["ready"])


if __name__ == "__main__":
    unittest.main()
