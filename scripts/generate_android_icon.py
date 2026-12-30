"""Generate high-resolution Smart Timetable AI — GVN Android launcher icons (legacy + adaptive).

Emerald Aurora palette: deep forest-obsidian (#052320) to luminous teal (#0D7E76)
with a champagne-gold framed monogram reading 'GVN'.
"""
from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
RES_DIR = ROOT / "mobile" / "android" / "app" / "src" / "main" / "res"

LEGACY_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

ADAPTIVE_FG_SIZES = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}


def load_bold_font(px_size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf",
        r"C:\Windows\Fonts\arialbd.ttf",
        r"C:\Windows\Fonts\calibrib.ttf",
        r"C:\Windows\Fonts\DejaVuSans-Bold.ttf",
        "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
    ]
    for path in candidates:
        p = Path(path)
        if p.exists():
            try:
                return ImageFont.truetype(str(p), px_size)
            except OSError:
                continue
    return ImageFont.load_default()


def make_gradient(size: int) -> Image.Image:
    base = Image.new("RGBA", (size, size))
    px = base.load()
    c1 = (5, 35, 32)      # #052320 deep emerald obsidian
    c2 = (13, 126, 118)   # #0D7E76 emerald aurora teal
    denom = max(1, (size - 1) * 2)
    for y in range(size):
        for x in range(size):
            t = (x + y) / denom
            r = int(c1[0] + (c2[0] - c1[0]) * t)
            g = int(c1[1] + (c2[1] - c1[1]) * t)
            b = int(c1[2] + (c2[2] - c1[2]) * t)
            px[x, y] = (r, g, b, 255)
    return base


def draw_gvn_mark(canvas: Image.Image, scale_box: tuple[float, float, float]) -> None:
    bx, by, bs = scale_box
    draw = ImageDraw.Draw(canvas, "RGBA")

    # Inner rounded glass frame with champagne-gold outline
    pad = bs * 0.12
    draw.rounded_rectangle(
        [bx + pad, by + pad, bx + bs - pad, by + bs - pad],
        radius=bs * 0.22,
        fill=(255, 255, 255, 24),
        outline=(245, 199, 107, 215),  # #F5C76B champagne gold
        width=max(2, round(bs * 0.032)),
    )

    # Bold centered "GVN" monogram
    font_size = max(12, round(bs * 0.30))
    font = load_bold_font(font_size)
    text = "GVN"
    bbox = draw.textbbox((0, 0), text, font=font)
    tw = bbox[2] - bbox[0]
    th = bbox[3] - bbox[1]
    tx = bx + (bs - tw) / 2 - bbox[0]
    ty = by + (bs - th) / 2 - bbox[1] - bs * 0.02

    # Soft shadow for crisp depth
    off = max(1, round(bs * 0.014))
    draw.text((tx, ty + off), text, font=font, fill=(2, 20, 18, 165))
    draw.text((tx, ty), text, font=font, fill=(255, 255, 255, 255))

    # Minimal gold underline accent pill beneath GVN
    bar_w = bs * 0.34
    bar_h = max(2, bs * 0.036)
    bar_x = bx + (bs - bar_w) / 2
    bar_y = by + bs * 0.72
    draw.rounded_rectangle(
        [bar_x, bar_y, bar_x + bar_w, bar_y + bar_h],
        radius=bar_h / 2,
        fill=(245, 199, 107, 235),
    )


def render_legacy_icon(target_size: int) -> Image.Image:
    hi = target_size * 4
    grad = make_gradient(hi)
    mask = Image.new("L", (hi, hi), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, hi - 1, hi - 1], radius=int(hi * 0.22), fill=255)

    out = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    out.paste(grad, (0, 0), mask)

    fg = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw_gvn_mark(fg, (0, 0, hi))
    out = Image.alpha_composite(out, fg)
    return out.resize((target_size, target_size), Image.Resampling.LANCZOS)


def render_adaptive_fg(target_size: int) -> Image.Image:
    hi = target_size * 2
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    pad = hi * 0.16
    draw_gvn_mark(canvas, (pad, pad, hi - pad * 2))
    return canvas.resize((target_size, target_size), Image.Resampling.LANCZOS)


def main() -> None:
    for folder, sz in LEGACY_SIZES.items():
        out_dir = RES_DIR / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        render_legacy_icon(sz).save(out_dir / "ic_launcher.png", "PNG")
        print(f"Wrote {folder}/ic_launcher.png ({sz}x{sz})")

    for folder, sz in ADAPTIVE_FG_SIZES.items():
        out_dir = RES_DIR / folder
        out_dir.mkdir(parents=True, exist_ok=True)
        render_adaptive_fg(sz).save(out_dir / "ic_launcher_foreground.png", "PNG")
        print(f"Wrote {folder}/ic_launcher_foreground.png ({sz}x{sz})")

    drawable_dir = RES_DIR / "drawable"
    drawable_dir.mkdir(parents=True, exist_ok=True)
    # Export a real PNG for native launch_background.xml (<bitmap> cannot reference adaptive-icon XML!)
    nodpi_dir = RES_DIR / "drawable-nodpi"
    nodpi_dir.mkdir(parents=True, exist_ok=True)
    launch_canvas = Image.new("RGBA", (320, 320), (0, 0, 0, 0))
    draw_gvn_mark(launch_canvas, (16, 16, 288))
    launch_canvas.save(nodpi_dir / "gvn_launch_logo.png", "PNG")
    print("Wrote drawable-nodpi/gvn_launch_logo.png (320x320)")

    (drawable_dir / "ic_launcher_background.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path android:pathData="M0,0h108v108h-108z">
        <aapt:attr name="android:fillColor">
            <gradient
                android:type="linear"
                android:startX="0"
                android:startY="0"
                android:endX="108"
                android:endY="108">
                <item android:offset="0" android:color="#FF052320" />
                <item android:offset="1" android:color="#FF0D7E76" />
            </gradient>
        </aapt:attr>
    </path>
</vector>
""",
        encoding="utf-8",
    )

    anydpi_dir = RES_DIR / "mipmap-anydpi-v26"
    anydpi_dir.mkdir(parents=True, exist_ok=True)
    (anydpi_dir / "ic_launcher.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
""",
        encoding="utf-8",
    )
    print("Wrote GVN Emerald Aurora adaptive icon XML")


if __name__ == "__main__":
    main()
