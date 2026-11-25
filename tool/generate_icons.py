"""Renders the launcher icon assets from assets/brand/*.svg.

Needs Microsoft Edge (headless rasteriser) and Pillow. Run from the repo root:
    python tool/generate_icons.py
Outputs: assets/brand/*.png, android/app/src/main/res/{mipmap,drawable}-*/ic_launcher*.png
The adaptive background colour lives in res/values/colors.xml (keep it equal to BACKGROUND).
"""
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
BRAND = ROOT / "assets" / "brand"
RES = ROOT / "android" / "app" / "src" / "main" / "res"
EDGE = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"
BACKGROUND = "#E9C9A0"
MASTER = 1024
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def render(svg: Path, out: Path) -> Image.Image:
    """Rasterises [svg] at MASTER px with a transparent background."""
    with tempfile.TemporaryDirectory() as tmp:
        page = Path(tmp) / "page.html"
        page.write_text(
            f'<body style="margin:0;background:transparent"><img src="{svg.as_uri()}" '
            f'style="display:block;width:{MASTER}px;height:{MASTER}px"></body>'
        )
        shot = Path(tmp) / "shot.png"
        subprocess.run(
            [EDGE, "--headless", "--disable-gpu", "--hide-scrollbars",
             "--default-background-color=00000000",
             f"--window-size={MASTER},{MASTER}", "--virtual-time-budget=2000",
             f"--screenshot={shot}", page.as_uri()],
            check=True, capture_output=True,
        )
        image = Image.open(shot).convert("RGBA")
        image.load()
    if image.size != (MASTER, MASTER):
        raise SystemExit(f"unexpected render size {image.size}")
    image.save(out)
    return image


def scaled(image: Image.Image, size: int) -> Image.Image:
    return image.resize((size, size), Image.LANCZOS)


def main() -> None:
    logo = render(BRAND / "tinla-logo.svg", BRAND / "icon-1024.png").convert("RGB")
    logo.save(BRAND / "icon-1024.png")
    scaled(logo, 512).save(BRAND / "play-store-icon-512.png")
    for density, factor in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        scaled(logo, factor).save(RES / f"mipmap-{density}" / "ic_launcher.png")

    for name, svg in (("foreground", "tinla-foreground.svg"), ("monochrome", "tinla-monochrome.svg")):
        layer = render(BRAND / svg, BRAND / f"icon-{name}-1024.png")
        for density, factor in DENSITIES.items():
            scaled(layer, round(108 * factor)).save(RES / f"drawable-{density}" / f"ic_launcher_{name}.png")


if __name__ == "__main__":
    main()
