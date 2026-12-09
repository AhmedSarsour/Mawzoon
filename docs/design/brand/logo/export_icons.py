"""Makes every app icon from the logo, into ./app-icons (same paths as the app).

python export_icons.py             # build only, the app is untouched
python export_icons.py --install   # build, then copy into ios/ android/ web/
Needs Google Chrome and ImageMagick (`magick`). Undo an install with git.
"""
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from build_logo import MOODS, icon

HERE = Path(__file__).parent
REPO = HERE.parents[3]
OUT = HERE / "app-icons"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"

# ---- knobs: canvas size around the mark, higher = smaller mark -----------
IOS_SIDE = 1240
ANDROID_SIDE = 1690     # Android crops hard: mark must fit the middle 61%
MASKABLE_SIDE = 1320    # web "maskable" crops to the middle 80%

IOS = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
RES = "android/app/src/main/res"
DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
ADAPTIVE_XML = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
"""


def render(markup, png, tmp):
    """SVG -> 1024px master PNG, transparency kept."""
    page = tmp / (png.stem + ".html")
    page.write_text('<body style="margin:0">' + markup.replace("<svg ", '<svg width="1024" height="1024" ', 1),
                    encoding="utf-8")
    subprocess.run([CHROME, "--headless", "--disable-gpu", "--default-background-color=00000000",
                    "--window-size=1024,1024", f"--screenshot={png}", page.as_uri()],
                   check=True, capture_output=True)


def resize(master, target, px, opaque):
    path = OUT / target
    path.parent.mkdir(parents=True, exist_ok=True)
    flatten = ["-background", MOODS["emerald"][1], "-alpha", "remove", "-alpha", "off"] if opaque else []
    subprocess.run(["magick", str(master), "-resize", f"{px}x{px}", *flatten, "-strip", str(path)], check=True)


def background(side):
    inner, outer = MOODS["emerald"][:2]
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1 1"><radialGradient id="g" cx=".5" cy=".5" r=".5">'
            f'<stop offset="0" stop-color="{inner}"/><stop offset="1" stop-color="{outer}"/></radialGradient>'
            '<rect width="1" height="1" fill="url(#g)"/></svg>')


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    with tempfile.TemporaryDirectory() as folder:
        tmp = Path(folder)
        art = {"ios": icon(IOS_SIDE), "fore": icon(ANDROID_SIDE, ground=False),
               "back": background(ANDROID_SIDE), "mask": icon(MASKABLE_SIDE)}
        master = {}
        for name, markup in art.items():
            master[name] = tmp / f"{name}.png"
            render(markup, master[name], tmp)

        # iOS: sizes come from Xcode's own list; the store rejects transparency.
        listing = json.loads((REPO / IOS / "Contents.json").read_text())
        for image in listing["images"]:
            points = float(image["size"].split("x")[0])
            px = round(points * int(image["scale"].rstrip("x")))
            resize(master["ios"], f"{IOS}/{image['filename']}", px, opaque=True)

        for density, k in DENSITIES.items():
            folder_name = f"{RES}/mipmap-{density}"
            resize(master["ios"], f"{folder_name}/ic_launcher.png", round(48 * k), opaque=True)
            resize(master["fore"], f"{folder_name}/ic_launcher_foreground.png", round(108 * k), opaque=False)
            resize(master["back"], f"{folder_name}/ic_launcher_background.png", round(108 * k), opaque=True)
        xml = OUT / RES / "mipmap-anydpi-v26" / "ic_launcher.xml"
        xml.parent.mkdir(parents=True, exist_ok=True)
        xml.write_text(ADAPTIVE_XML)

        resize(master["ios"], "web/favicon.png", 64, opaque=True)
        for px in (192, 512):
            resize(master["ios"], f"web/icons/Icon-{px}.png", px, opaque=True)
            resize(master["mask"], f"web/icons/Icon-maskable-{px}.png", px, opaque=True)

    files = [f for f in OUT.rglob("*") if f.is_file()]
    print(f"built {len(files)} files in {OUT}")
    if "--install" in sys.argv:
        shutil.copytree(OUT, REPO, dirs_exist_ok=True)
        print(f"installed into {REPO}")


if __name__ == "__main__":
    main()
