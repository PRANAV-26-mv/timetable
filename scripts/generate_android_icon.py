"""Generate high-resolution Smart Timetable AI Android launcher icons (legacy + adaptive).

Renders crisp anti-aliased icons matching frontend/assets/favicon.svg:
deep slate-to-royal-blue gradient with a clean white glass calendar mark.
"""
from __future__ import annotations

from pathlib import Path
from PIL import Image, ImageDraw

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


def make_gradient(size: int) -> Image.Image:
    base = Image.new("RGBA", (size, size))
    px = base.load()
    c1 = (15, 23, 42)     # #0f172a
    c2 = (37, 99, 235)    # #2563eb
    denom = max(1, (size - 1) * 2)
    for y in range(size):
        for x in range(size):
            t = (x + y) / denom
            r = int(c1[0] + (c2[0] - c1[0]) * t)
            g = int(c1[1] + (c2[1] - c1[1]) * t)
            b = int(c1[2] + (c2[2] - c1[2]) * t)
            px[x, y] = (r, g, b, 255)
    return base


def draw_calendar_mark(canvas: Image.Image, scale_box: tuple[float, float, float, float]) -> None:
    """Draw the Smart Timetable calendar emblem inside scale_box (left, top, size, stroke_scale)."""
    bx, by, bs, sw_mul = scale_box
    draw = ImageDraw.Draw(canvas, "RGBA")

    def sx(v: float) -> float:
        return bx + (v / 64.0) * bs

    def sy(v: float) -> float:
        return by + (v / 64.0) * bs

    def sw(v: float) -> int:
        return max(1, round((v / 64.0) * bs * sw_mul))

    # Glass calendar body fill + crisp white border
    draw.rounded_rectangle(
        [sx(14), sy(16), sx(50), sy(50)],
        radius=sx(7) - sx(0),
        fill=(255, 255, 255, 42),
        outline=(255, 255, 255, 240),
        width=sw(2.8),
    )
    # Header bar inside calendar
    draw.line([sx(14), sy(27.5), sx(50), sy(27.5)], fill=(255, 255, 255, 235), width=sw(2.6))

    # Calendar rings (top tabs)
    for rx in (23, 41):
        draw.line([sx(rx), sy(11.5), sx(rx), sy(20.5)], fill=(255, 255, 255, 255), width=sw(3.2))
        r_cap = sw(1.6)
        draw.ellipse([sx(rx) - r_cap, sy(11.5) - r_cap, sx(rx) + r_cap, sy(11.5) + r_cap], fill=(255, 255, 255, 255))
        draw.ellipse([sx(rx) - r_cap, sy(20.5) - r_cap, sx(rx) + r_cap, sy(20.5) + r_cap], fill=(255, 255, 255, 255))

    # Subtle timetable slots inside calendar
    dot_r = (3.0 / 64.0) * bs
    draw.ellipse([sx(24.5) - dot_r, sy(35.8) - dot_r, sx(24.5) + dot_r, sy(35.8) + dot_r], fill=(255, 255, 255, 255))
    draw.rounded_rectangle([sx(30.5), sy(33.2), sx(43.5), sy(38.4)], radius=(2.6 / 64.0) * bs, fill=(255, 255, 255, 235))
    draw.rounded_rectangle([sx(21.5), sy(41.8), sx(39.0), sy(45.8)], radius=(2.0 / 64.0) * bs, fill=(255, 255, 255, 175))


def render_legacy_icon(target_size: int) -> Image.Image:
    # Supersample 4x for razor-sharp anti-aliasing
    hi = target_size * 4
    grad = make_gradient(hi)
    mask = Image.new("L", (hi, hi), 0)
    mdraw = ImageDraw.Draw(mask)
    mdraw.rounded_rectangle([0, 0, hi - 1, hi - 1], radius=int(hi * 0.22), fill=255)

    out = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    out.paste(grad, (0, 0), mask)

    # Slight soft inner highlight rim on its own transparent overlay
    rim_layer = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    rim = ImageDraw.Draw(rim_layer, "RGBA")
    rim.rounded_rectangle(
        [hi * 0.015, hi * 0.015, hi * 0.985, hi * 0.985],
        radius=int(hi * 0.21),
        outline=(255, 255, 255, 75),
        width=max(2, int(hi * 0.014)),
    )
    out = Image.alpha_composite(out, rim_layer)

    # Draw calendar emblem on a transparent layer and alpha-composite for crisp translucency
    fg = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    draw_calendar_mark(fg, (0, 0, hi, 1.0))
    out = Image.alpha_composite(out, fg)
    return out.resize((target_size, target_size), Image.Resampling.LANCZOS)


def render_adaptive_fg(target_size: int) -> Image.Image:
    hi = target_size * 2
    canvas = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    # Keep emblem comfortably inside Android's 66/108 adaptive safe zone
    pad = hi * 0.16
    draw_calendar_mark(canvas, (pad, pad, hi - pad * 2, 1.0))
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

    # Adaptive background gradient drawable (API 26+)
    drawable_dir = RES_DIR / "drawable"
    drawable_dir.mkdir(parents=True, exist_ok=True)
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
                <item android:offset="0" android:color="#FF0F172A" />
                <item android:offset="1" android:color="#FF2563EB" />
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
    print("Wrote adaptive icon XML (mipmap-anydpi-v26/ic_launcher.xml)")


if __name__ == "__main__":
    main()
