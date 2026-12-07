from __future__ import annotations

import json
import os
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

import main as bilisub_main
from core import transcribe


class TestConfigAndHardwareFallback(unittest.TestCase):
    def test_load_config_reads_env_override_with_bom_and_resolves_relative_paths(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cfg_file = Path(tmp) / "user_config.json"
            payload = {
                "deepseek": {"base_url": "https://api.deepseek.com", "model": "deepseek-chat"},
                "whisper": {"model": "medium", "download_root": "models"},
                "paths": {"output_dir": "output"},
            }
            cfg_file.write_bytes(b"\xef\xbb\xbf" + json.dumps(payload).encode("utf-8"))

            with mock.patch.dict(
                os.environ,
                {
                    "ENGLISH_LEARN_CONFIG_PATH": str(cfg_file),
                    "DEEPSEEK_API_KEY": "sk-test-env",
                },
                clear=False,
            ):
                loaded = bilisub_main.load_config()

            self.assertEqual(loaded["deepseek"]["api_key"], "sk-test-env")
            self.assertEqual(loaded["paths"]["output_dir"], str((ROOT / "output").resolve()))
            self.assertEqual(
                loaded["whisper"]["download_root"],
                str((ROOT / "models").resolve()),
            )
            self.assertEqual(loaded["whisper"]["model"], "medium")

    def test_whisper_auto_device_uses_cpu_int8_without_cuda(self) -> None:
        calls: list[dict] = []

        class FakeWhisperModel:
            def __init__(self, model_ref: str, **kwargs):
                calls.append({"model_ref": model_ref, **kwargs})

        fake_module = types.SimpleNamespace(WhisperModel=FakeWhisperModel)
        with (
            mock.patch.dict(sys.modules, {"faster_whisper": fake_module}),
            mock.patch.object(transcribe, "_patch_av"),
            mock.patch.object(transcribe, "_prepare_cuda"),
            mock.patch.object(transcribe, "_has_cuda_device", return_value=False),
        ):
            transcribe._load_model(
                {
                    "model": "small",
                    "device": "auto",
                    "compute_type": "auto",
                    "download_root": "models",
                }
            )

        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0]["device"], "cpu")
        self.assertEqual(calls[0]["compute_type"], "int8")
        self.assertEqual(calls[0]["download_root"], str((ROOT / "models").resolve()))

    def test_whisper_cuda_failure_falls_back_to_cpu_int8(self) -> None:
        calls: list[dict] = []

        class FakeWhisperModel:
            def __init__(self, model_ref: str, **kwargs):
                calls.append({"model_ref": model_ref, **kwargs})
                if kwargs.get("device") == "cuda":
                    raise RuntimeError("CUDA driver version is insufficient")

        fake_module = types.SimpleNamespace(WhisperModel=FakeWhisperModel)
        with (
            mock.patch.dict(sys.modules, {"faster_whisper": fake_module}),
            mock.patch.object(transcribe, "_patch_av"),
            mock.patch.object(transcribe, "_prepare_cuda"),
        ):
            transcribe._load_model(
                {
                    "model": "large-v3",
                    "device": "cuda",
                    "compute_type": "float16",
                    "download_root": "models",
                }
            )

        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[0]["device"], "cuda")
        self.assertEqual(calls[0]["compute_type"], "float16")
        self.assertEqual(calls[1]["device"], "cpu")
        self.assertEqual(calls[1]["compute_type"], "int8")


if __name__ == "__main__":
    unittest.main()
