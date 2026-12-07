"""从清华镜像批量下载 wheel，供本地离线安装。

背景：本机 pip 走代理访问镜像源会拿到 403，而 Python 直连镜像源正常且速度很快。
所以绕开 pip 的索引解析，自己把 wheel 拉下来，再用 --no-index 本地安装。
依赖树靠解析 wheel 内的 METADATA 自动递归补全。
"""
from __future__ import annotations

import json
import re
import sys
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

INDEX = "https://pypi.tuna.tsinghua.edu.cn/simple"
OUT = Path("D:/BiliSub/wheels")
PY = "313"

SEEDS = [
    ("faster-whisper", None),
    ("requests", None),
    ("yt-dlp", None),
    ("huggingface-hub", "0.30.2"),
]

PIN = {"huggingface-hub": "0.30.2"}


def fetch_json(pkg: str) -> dict:
    url = f"{INDEX}/{pkg}/"
    req = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.pypi.simple.v1+json",
            "User-Agent": "pip/25.2",
        },
    )
    with urllib.request.urlopen(req, timeout=40) as r:
        return json.loads(r.read())


def compatible(fn: str) -> bool:
    if not fn.endswith(".whl"):
        return False
    if "none-any" in fn:
        return True
    if f"cp{PY}" in fn and "win_amd64" in fn:
        return True
    if "abi3-win_amd64" in fn:
        return True
    if "none-win_amd64" in fn:
        return True
    return False


def version_of(fn: str) -> tuple:
    parts = fn[: -len(".whl")].split("-")
    if len(parts) < 2:
        return ()
    v = parts[1]
    if not re.fullmatch(r"[\d.]+", v):
        return ()
    return tuple(int(x) for x in v.split(".") if x.isdigit())


def download(pkg: str, want: str | None) -> Path | None:
    try:
        data = fetch_json(pkg)
    except Exception as e:  # noqa: BLE001
        print(f"[跳过] {pkg}: {e}")
        return None

    cands = [
        f
        for f in data.get("files", [])
        if compatible(f["filename"]) and version_of(f["filename"])
    ]
    if want:
        wt = tuple(int(x) for x in want.split("."))
        cands = [f for f in cands if version_of(f["filename"])[: len(wt)] == wt]
    if not cands:
        print(f"[无兼容 wheel] {pkg} {want or ''}")
        return None

    best = max(cands, key=lambda f: version_of(f["filename"]))
    fn = best["filename"]
    dest = OUT / fn
    if dest.exists() and dest.stat().st_size == best.get("size", -1):
        return dest

    abs_url = urllib.parse.urljoin(f"{INDEX}/{pkg}/", best["url"])
    try:
        req = urllib.request.Request(abs_url, headers={"User-Agent": "pip/25.2"})
        with urllib.request.urlopen(req, timeout=300) as r:
            blob = r.read()
        dest.write_bytes(blob)
        print(f"[下载] {fn}  {len(blob) / 1e6:.1f} MB")
        return dest
    except Exception as e:  # noqa: BLE001
        print(f"[失败] {fn}: {e}")
        return None


def deps_of(whl: Path) -> list[str]:
    try:
        with zipfile.ZipFile(whl) as z:
            metas = [n for n in z.namelist() if n.endswith(".dist-info/METADATA")]
            if not metas:
                return []
            txt = z.read(metas[0]).decode("utf-8", "replace")
    except Exception:  # noqa: BLE001
        return []

    out: list[str] = []
    for line in txt.splitlines():
        if not line.startswith("Requires-Dist:"):
            continue
        spec = line.split(":", 1)[1].strip()
        if 'extra ==' in spec:
            continue
        m = re.match(r"^([A-Za-z0-9][A-Za-z0-9._-]*)", spec)
        if m:
            name = m.group(1).lower().replace("_", "-")
            out.append(name)
    return out


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    queue: list[str] = [p for p, _ in SEEDS]
    seen: set[str] = set()
    rounds = 0

    while queue and rounds < 200:
        pkg = queue.pop(0)
        rounds += 1
        if pkg in seen:
            continue
        seen.add(pkg)
        path = download(pkg, PIN.get(pkg))
        if path:
            for d in deps_of(path):
                if d not in seen:
                    queue.append(d)

    print(f"完成，共处理 {len(seen)} 个包，wheel 目录：{OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
