"""PyAV 兼容性补丁，供转写与能量精修模块共用，避免循环依赖。"""
from __future__ import annotations


def patch_av() -> None:
    import av

    if getattr(av.open, "_bili_patched", False):
        return
    original = av.open

    def _open(*args, **kwargs):
        kwargs.pop("metadata_errors", None)
        return original(*args, **kwargs)

    _open._bili_patched = True  # type: ignore[attr-defined]
    av.open = _open  # type: ignore[assignment]
