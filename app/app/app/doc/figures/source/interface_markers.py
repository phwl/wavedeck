# Crops the WaveDeck window from a screenshot (window content below the macOS title bar), writes ui.png and
# callouts.json for the deck, and draws the numbered markers for Figure 14 of the manual.
# Usage: python3 interface_markers.py screenshot.png ui.png callouts.json ../fig14-interface.png
from PIL import Image, ImageDraw, ImageFont
import json, sys
SRC, CROP = sys.argv[1], (87, 74, 1250, 906)        # window content, below the macOS title bar
UI, CALLOUTS, FIG = sys.argv[2], sys.argv[3], sys.argv[4]
im = Image.open(SRC).convert('RGB').crop(CROP); im.save(UI); W, H = im.size
R = 12                                               # marker radius in pixels
pts = {1: (290, 31), 2: (150, 71), 3: (504, 71), 4: (930, 71), 5: (1083, 70), 6: (724, 147), 7: (55, 183),
       8: (812, 183), 9: (676, 209), 10: (940, 245), 11: (785, 285), 12: (592, 315), 13: (560, 560)}
json.dump({str(k): [x / W, y / H] for k, (x, y) in pts.items()}, open(CALLOUTS, 'w'))
S = 4; ov = Image.new('RGBA', (W * S, H * S), (0, 0, 0, 0)); d = ImageDraw.Draw(ov); r = R * S
font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', int(R * 1.05 * S))
for k, (x, y) in pts.items():
    cx, cy = x * S, y * S
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(0xE6, 0x46, 0x26, 255), outline=(255, 255, 255, 255), width=int(1.5 * S))
    t = str(k); b = d.textbbox((0, 0), t, font=font)
    d.text((cx - (b[0] + b[2]) / 2, cy - (b[1] + b[3]) / 2), t, font=font, fill=(255, 255, 255, 255))
out = im.convert('RGBA'); out.alpha_composite(ov.resize((W, H), Image.LANCZOS)); out.convert('RGB').save(FIG)
