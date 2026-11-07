from __future__ import annotations

import argparse
from pathlib import Path

from PIL import Image, ImageDraw


ANDROID_DENSITIES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

ADAPTIVE_DENSITIES = {
    "mdpi": 108,
    "hdpi": 162,
    "xhdpi": 216,
    "xxhdpi": 324,
    "xxxhdpi": 432,
}


def rounded_mask(size: int, radius: int) -> Image.Image:
    scale = 4
    mask = Image.new("L", (size * scale, size * scale), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(
        (0, 0, size * scale - 1, size * scale - 1),
        radius=radius * scale,
        fill=255,
    )
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def circular_mask(size: int) -> Image.Image:
    scale = 4
    mask = Image.new("L", (size * scale, size * scale), 0)
    draw = ImageDraw.Draw(mask)
    draw.ellipse(
        (0, 0, size * scale - 1, size * scale - 1),
        fill=255,
    )
    return mask.resize((size, size), Image.Resampling.LANCZOS)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", type=Path, required=True)
    args = parser.parse_args()

    root = Path(__file__).resolve().parents[1]
    source = Image.open(args.source).convert("RGBA")
    width, height = source.size
    side = min(width, height)
    left = (width - side) // 2
    top = (height - side) // 2
    cropped = source.crop((left, top, left + side, top + side))
    cropped.putalpha(rounded_mask(side, round(side * 0.215)))

    master_size = 1024
    master = cropped.resize(
        (master_size, master_size),
        Image.Resampling.LANCZOS,
    )
    branding_dir = root / "assets" / "branding"
    branding_dir.mkdir(parents=True, exist_ok=True)
    master.save(branding_dir / "powerbit-icon-1024.png")

    android_root = root / "android" / "app" / "src" / "main" / "res"
    for density, size in ANDROID_DENSITIES.items():
        output_dir = android_root / f"mipmap-{density}"
        output_dir.mkdir(parents=True, exist_ok=True)
        icon = master.resize((size, size), Image.Resampling.LANCZOS)
        icon.save(output_dir / "ic_launcher.png")

        round_icon = icon.copy()
        round_icon.putalpha(circular_mask(size))
        round_icon.save(output_dir / "ic_launcher_round.png")

    for density, size in ADAPTIVE_DENSITIES.items():
        output_dir = android_root / f"mipmap-{density}"
        output_dir.mkdir(parents=True, exist_ok=True)
        foreground = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        inner_size = round(size * 0.74)
        inner = master.resize(
            (inner_size, inner_size),
            Image.Resampling.LANCZOS,
        )
        offset = (size - inner_size) // 2
        foreground.alpha_composite(inner, (offset, offset))
        foreground.save(output_dir / "ic_launcher_foreground.png")

    adaptive_dir = android_root / "mipmap-anydpi-v26"
    adaptive_dir.mkdir(parents=True, exist_ok=True)
    (adaptive_dir / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    (adaptive_dir / "ic_launcher_round.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )
    values_dir = android_root / "values"
    values_dir.mkdir(parents=True, exist_ok=True)
    (values_dir / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#121210</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )

    windows_icon = root / "windows" / "runner" / "resources" / "app_icon.ico"
    master.save(
        windows_icon,
        format="ICO",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
    )

    print(f"Generated powerbit icons from {args.source}")
    print(f"Master: {branding_dir / 'powerbit-icon-1024.png'}")
    print(f"Windows: {windows_icon}")
    print(f"Android: {android_root}")


if __name__ == "__main__":
    main()
