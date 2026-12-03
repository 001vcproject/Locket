#!/usr/bin/env python3
"""Regenerate all Locket app icons from the brand logo (R-066, R-074).

Source: assets/brand/locket-logo.svg — a 2000x2000 SVG with a cream
#FEFBED rounded square, a dark #343A40 "L" path and a dark dot circle.
The logo SVG itself is never changed; this script only renders it.

No-crop rule (R-074, D-047): the icon must show the logo exactly as
sent — the full cream rounded square with the L mark and dot inside
it, fully visible, with no launcher mask cutting its corners. The
whole artwork is therefore rendered scaled down with a margin, so the
rounded square fits inside the part of the icon a launcher can never
crop, and the padding around it blends with the background.

Outputs:
  * Android legacy launcher icons in
    android/app/src/main/res/mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/
    at 48, 72, 96, 144 and 192 px. They use the same no-crop artwork
    as the adaptive foreground (full rounded square scaled into the
    safe zone, transparent padding around it), so a launcher mask
    cannot cut the square's corners either.
  * Android adaptive-icon foreground PNGs at the same densities,
    sized for the 108dp adaptive layer (108, 162, 216, 324, 432 px).
    The foreground carries the FULL artwork (rounded square + L +
    dot) on a transparent background; the background colour lives in
    res/values/ic_launcher_background.xml (#FEFBED) and the XML files
    in res/mipmap-anydpi-v26/ reference it, so the transparent
    padding around the square shows the same cream as the square
    itself and the two blend seamlessly. This script does not rewrite
    those XML files, it only regenerates the PNGs.
  * Windows icon windows/runner/resources/app_icon.ico (multi-size
    ICO: 16, 32, 48, 256 px) from the full artwork, rendered
    full-bleed: Windows applies no launcher mask, so no margin is
    needed there.

Safe zone (no-crop scale): the visible safe zone of an adaptive icon
is the central 66dp of the 108dp layer, i.e. 61.11% of the canvas.
The cream rounded square in the source SVG spans x 63.24..1936.76
and y 63.24..1936.76 (width 1873.52, centred on 1000,1000), so the
whole artwork is scaled by (66/108 * 2000) / 1873.52 = 0.65237 around
the canvas centre. The scaled square is 1222.22 viewBox units wide
(61.11% of the canvas), so no launcher mask (circle, squircle,
rounded square) ever crops the rounded square, the L, or the dot.
The same scale is used for the legacy icons, so both icon kinds show
the identical artwork at the identical relative size.

Requires: cairosvg and Pillow (pip install cairosvg Pillow).
Run from the project root:  python3 tools/generate_icons.py
"""

import re
import sys
from pathlib import Path

import cairosvg
from PIL import Image

PROJECT_ROOT = Path(__file__).resolve().parent.parent
LOGO_SVG = PROJECT_ROOT / "assets" / "brand" / "locket-logo.svg"
ANDROID_RES = PROJECT_ROOT / "android" / "app" / "src" / "main" / "res"
WINDOWS_ICO = PROJECT_ROOT / "windows" / "runner" / "resources" / "app_icon.ico"

# Legacy launcher icon sizes, in px, per density bucket.
LEGACY_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Adaptive-icon foreground sizes: 108dp at each density, in px.
FOREGROUND_SIZES = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}

ICO_SIZES = [(16, 16), (32, 32), (48, 48), (256, 256)]

# Geometry of the cream rounded square in the source SVG viewBox
# (2000x2000): <rect x="63.24" y="63.24" width="1873.52"
# height="1873.52" rx="409.26"/>. The square is centred on (1000, 1000),
# which is also the canvas centre, and the L mark + dot sit inside it.
VIEWBOX = 2000.0
SQUARE_MIN = 63.24
SQUARE_SIZE = 1873.52
SQUARE_CENTRE = SQUARE_MIN + SQUARE_SIZE / 2.0  # 1000.0
# Fraction of the 108dp adaptive layer that stays visible under any mask.
SAFE_ZONE_FRACTION = 66.0 / 108.0
# Scale that fits the whole rounded square inside the safe zone:
# (66/108 * 2000) / 1873.52 = 0.65237.
NO_CROP_SCALE = (SAFE_ZONE_FRACTION * VIEWBOX) / SQUARE_SIZE


def nocrop_svg(source: str) -> str:
    """Return a variant SVG with the FULL artwork (rounded square + L
    mark + dot) scaled into the safe zone on a transparent background.

    Nothing is stripped out: the cream rounded-square <rect> stays, and
    the path data is copied verbatim from the source, never hand-drawn.
    The whole artwork is wrapped in one transform that scales it around
    the canvas centre, so the rounded square — 1873.52 viewBox units
    wide — ends up 61.11% of the canvas wide, with transparent padding
    around it. On Android that padding shows the cream adaptive-icon
    background behind it; on the legacy icon it stays transparent, so
    the rounded square itself is the visible shape in both cases.
    """
    if not re.search(r"<rect[^>]*/>", source):
        raise ValueError("Could not find the background <rect> in the logo SVG")
    transform = (
        f"translate({VIEWBOX / 2:.2f} {VIEWBOX / 2:.2f}) "
        f"scale({NO_CROP_SCALE:.5f}) "
        f"translate({-SQUARE_CENTRE:.2f} {-SQUARE_CENTRE:.2f})"
    )
    wrapped = source.replace(
        '<g id="Layer_2"',
        f'<g transform="{transform}"><g id="Layer_2"',
        1,
    )
    if wrapped == source:
        raise ValueError("Could not find the Layer_2 group in the logo SVG")
    return wrapped.replace("</svg>", "</g></svg>", 1)


def render_png(svg_text: str, size: int, dest: Path) -> None:
    """Render an SVG string to a square PNG of the given size."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(
        bytestring=svg_text.encode("utf-8"),
        write_to=str(dest),
        output_width=size,
        output_height=size,
    )


def main() -> int:
    if not LOGO_SVG.exists():
        print(f"Logo SVG not found: {LOGO_SVG}", file=sys.stderr)
        return 1
    source = LOGO_SVG.read_text(encoding="utf-8")
    # One shared no-crop artwork for the legacy icons and the adaptive
    # foreground: the full rounded square inside the safe zone.
    artwork = nocrop_svg(source)

    for bucket, size in LEGACY_SIZES.items():
        dest = ANDROID_RES / bucket / "ic_launcher.png"
        render_png(artwork, size, dest)
        print(f"Legacy {bucket}: {size}x{size} -> {dest.relative_to(PROJECT_ROOT)}")

    for bucket, size in FOREGROUND_SIZES.items():
        dest = ANDROID_RES / bucket / "ic_launcher_foreground.png"
        render_png(artwork, size, dest)
        print(f"Foreground {bucket}: {size}x{size} -> {dest.relative_to(PROJECT_ROOT)}")

    # Windows ICO: render the full artwork full-bleed at 256px, then
    # store it at 16, 32, 48 and 256 px in a single .ico file. Windows
    # applies no launcher mask, so the square needs no margin here.
    tmp_png = PROJECT_ROOT / ".icon-256-tmp.png"
    try:
        render_png(source, 256, tmp_png)
        image = Image.open(tmp_png).convert("RGBA")
        WINDOWS_ICO.parent.mkdir(parents=True, exist_ok=True)
        image.save(str(WINDOWS_ICO), format="ICO", sizes=ICO_SIZES)
        print(f"Windows ICO: {ICO_SIZES} -> {WINDOWS_ICO.relative_to(PROJECT_ROOT)}")
    finally:
        tmp_png.unlink(missing_ok=True)

    print("Done.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
