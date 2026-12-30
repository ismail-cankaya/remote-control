"""Uygulama simgelerini app-icon.svg'den üretir (Edge ve Pillow gerekir).

24 px ve altı app-icon-small.svg'dendir: imleç daha büyük, telefondaki çizgi yok, çizgiler
16 px'te tam piksele oturur.

Kullanım: python branding/build_icons.py <çıktı klasörü>
Çıktı: app_icon.ico, mipmap-*/ic_launcher.png ve önizleme için icon-1024.png.
"""

import io
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

EDGE = Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")
ICO_SIZES = [16, 20, 24, 32, 40, 48, 64, 128, 256]
MIPMAPS = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
RENDER = 1024
SMALL = 24


def render(svg: str) -> Image.Image:
    """SVG'yi saydam zeminde RENDER x RENDER çizer."""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        page, shot = Path(tmp, "icon.html"), Path(tmp, "icon.png")
        page.write_text(
            f"<style>*{{margin:0}}svg{{display:block;width:{RENDER}px;height:{RENDER}px}}</style>{svg}",
            encoding="utf-8",
        )
        subprocess.run(
            [EDGE, "--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
             "--default-background-color=00000000", f"--user-data-dir={Path(tmp, 'profile')}",
             f"--window-size={RENDER},{RENDER}", f"--screenshot={shot}", page.as_uri()],
            check=True, capture_output=True, timeout=60,
        )
        return Image.open(io.BytesIO(shot.read_bytes())).convert("RGBA")


def main() -> None:
    out = Path(sys.argv[1])
    icon, small = (
        render(Path(__file__).with_name(n).read_text(encoding="utf-8")) for n in ("app-icon.svg", "app-icon-small.svg")
    )
    out.mkdir(parents=True, exist_ok=True)
    icon.save(out / "icon-1024.png")
    frames = [small.resize((s, s), Image.BOX) if s <= SMALL else icon.resize((s, s), Image.LANCZOS) for s in ICO_SIZES]
    frames[-1].save(out / "app_icon.ico", sizes=[(s, s) for s in ICO_SIZES], append_images=frames[:-1])
    for name, size in MIPMAPS.items():
        folder = out / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        icon.resize((size, size), Image.LANCZOS).save(folder / "ic_launcher.png", optimize=True)


if __name__ == "__main__":
    main()
