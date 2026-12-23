#!/usr/bin/env python3
"""Draws the app icon and writes every size Android and iOS need.
Needs Pillow. Run from the project root."""
import json
import pathlib

from PIL import Image, ImageDraw

INK, YELLOW, WHITE = (20, 24, 31), (255, 198, 41), (255, 255, 255)
# A voice where the grip of a dumbbell would be.
BARS = [0.42, 0.78, 0.42]
PLATES = [(0.80, 0.62), (0.58, 1.02)]  # distance from the middle, height


def draw(size, plate, bars, scale, background=None):
    """[scale] is the disc's share of the canvas."""
    big = size * 4
    img = Image.new("RGBA", (big, big), background or (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c, r = big / 2, big * scale / 2
    if plate:
        d.ellipse([c - r, c - r, c + r, c + r], fill=plate)
        r *= 0.88  # room between the dumbbell and the edge
    else:
        r *= 1.0

    def bar(x, height, width):
        w, h = r * width / 2, r * height / 2
        d.rounded_rectangle([c + r * x - w, c - h, c + r * x + w, c + h], w * 0.7, fill=bars)

    d.rounded_rectangle([c - r * 0.94, c - r * 0.055, c + r * 0.94, c + r * 0.055], r * 0.05, fill=bars)
    for x, height in PLATES:
        bar(-x, height, 0.17)
        bar(x, height, 0.17)
    for i, height in enumerate(BARS):
        bar((i - 1) * 0.225, height, 0.12)
    return img.resize((size, size), Image.LANCZOS)


res = pathlib.Path("android/app/src/main/res")
for name, k in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
    folder = res / f"mipmap-{name}"
    folder.mkdir(parents=True, exist_ok=True)
    # Older Android: a finished picture.
    draw(int(48 * k), YELLOW, INK, 0.94).save(folder / "ic_launcher.png")
    # Android 8+: layers it masks itself. Only the middle 66 of 108 is safe.
    draw(int(108 * k), YELLOW, INK, 0.56).save(folder / "ic_launcher_foreground.png")
    # Android 13+ themed icons: one colour, so only the bars.
    draw(int(108 * k), None, WHITE, 0.52).save(folder / "ic_launcher_monochrome.png")
    drawable = res / f"drawable-{name}"
    drawable.mkdir(parents=True, exist_ok=True)
    # Notifications: a white shape on nothing, or Android shows a grey square.
    draw(int(24 * k), None, WHITE, 1.0).save(drawable / "ic_notification.png")
    draw(int(96 * k), YELLOW, INK, 1.0).save(drawable / "splash.png")

adaptive = res / "mipmap-anydpi-v26"
adaptive.mkdir(parents=True, exist_ok=True)
(adaptive / "ic_launcher.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/brand_ink"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
""")
(res / "values" / "colors.xml").write_text("""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="brand_ink">#14181F</color>
</resources>
""")
splash = """<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/brand_ink"/>
    <item><bitmap android:gravity="center" android:src="@drawable/splash"/></item>
</layer-list>
"""
for folder in ("drawable", "drawable-v21"):
    (res / folder / "launch_background.xml").write_text(splash)
# Android 12+ draws its own splash from the launcher icon and this colour.
for folder, parent in (("values-v31", "Light"), ("values-night-v31", "Black")):
    (res / folder).mkdir(exist_ok=True)
    (res / folder / "styles.xml").write_text(f"""<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/Theme.{parent}.NoTitleBar">
        <item name="android:windowSplashScreenBackground">@color/brand_ink</item>
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
    <style name="NormalTheme" parent="@android:style/Theme.{parent}.NoTitleBar">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
""")

ios = pathlib.Path("ios/Runner/Assets.xcassets/AppIcon.appiconset")
if ios.exists():
    for image in json.loads((ios / "Contents.json").read_text())["images"]:
        size = round(float(image["size"].split("x")[0]) * int(image["scale"][0]))
        # Apple rejects transparent icons.
        draw(size, YELLOW, INK, 0.74, INK + (255,)).convert("RGB").save(ios / image["filename"])
# Not "icons": many Apache servers use that address for their own pictures.
web = pathlib.Path("web")
(web / "app-icons").mkdir(parents=True, exist_ok=True)
for size in (192, 512):
    draw(size, YELLOW, INK, 1.0).save(web / "app-icons" / f"Icon-{size}.png")
    # Maskable: the system cuts the shape, so fill the square.
    draw(size, YELLOW, INK, 0.74, INK + (255,)).convert("RGB").save(
        web / "app-icons" / f"Icon-maskable-{size}.png")
draw(180, YELLOW, INK, 0.74, INK + (255,)).convert("RGB").save(web / "app-icons" / "apple-touch-icon.png")
draw(48, YELLOW, INK, 1.0).save(web / "favicon.png")
draw(48, YELLOW, INK, 1.0).save(web / "favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)])

pathlib.Path("store").mkdir(exist_ok=True)
draw(512, YELLOW, INK, 0.74, INK + (255,)).convert("RGB").save("store/icon-512.png")
print("Icons written.")
