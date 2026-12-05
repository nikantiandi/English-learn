"""生成 BiliSub Studio 的应用图标。

深绿圆角底 + 奶油色衬线 E，与侧栏品牌一致。
运行：python tools/make_icon.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT_ICO = ROOT / "windows" / "runner" / "resources" / "app_icon.ico"
PREVIEW = ROOT / ".shots" / "icon_preview"

SIZE = 1024
PAD = 52
RADIUS = 220


def build() -> Image.Image:
    image = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))

    gradient = Image.new("RGB", (SIZE, SIZE))
    top = (46, 61, 36)
    bottom = (26, 35, 21)
    draw = ImageDraw.Draw(gradient)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        color = tuple(round(top[i] * (1 - t) + bottom[i] * t) for i in range(3))
        draw.line([(0, y), (SIZE, y)], fill=color)

    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (PAD, PAD, SIZE - PAD, SIZE - PAD),
        radius=RADIUS,
        fill=255,
    )
    image.paste(gradient, (0, 0), mask)

    canvas = ImageDraw.Draw(image)
    canvas.rounded_rectangle(
        (PAD, PAD, SIZE - PAD, SIZE - PAD),
        radius=RADIUS,
        outline=(104, 124, 78, 190),
        width=7,
    )

    font = ImageFont.truetype(r"C:\Windows\Fonts\georgiab.ttf", 560)
    text = "E"
    bbox = font.getbbox(text)
    text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    x = (SIZE - text_w) / 2 - bbox[0]
    y = (SIZE - text_h) / 2 - bbox[1] - 18

    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).text(
        (x + 10, y + 16),
        text,
        font=font,
        fill=(0, 0, 0, 90),
    )
    image.alpha_composite(shadow)

    canvas.text((x, y), text, font=font, fill=(250, 247, 233, 255))

    # 右下角的鼠尾草绿小方块，作为“精听/播放”的暗示。
    accent = 96
    margin = PAD + 78
    canvas.rounded_rectangle(
        (SIZE - margin - accent, SIZE - margin - accent, SIZE - margin, SIZE - margin),
        radius=30,
        fill=(143, 168, 104, 255),
    )

    return image


def main() -> None:
    icon = build()
    PREVIEW.mkdir(parents=True, exist_ok=True)
    icon.resize((512, 512), Image.LANCZOS).save(PREVIEW / "icon_512.png")
    icon.resize((256, 256), Image.LANCZOS).save(PREVIEW / "icon_256.png")
    icon.resize((48, 48), Image.LANCZOS).save(PREVIEW / "icon_48.png")
    icon.resize((32, 32), Image.LANCZOS).save(PREVIEW / "icon_32.png")
    icon.resize((16, 16), Image.LANCZOS).save(PREVIEW / "icon_16.png")

    OUT_ICO.parent.mkdir(parents=True, exist_ok=True)
    icon.save(
        OUT_ICO,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )
    print(f"icon written: {OUT_ICO}")


if __name__ == "__main__":
    main()