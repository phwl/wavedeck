"""Figure 14 of the manual: the main window (main-window.png) with its regions numbered as in Table 9.

    python3 annotate_main_window.py      -> ../fig14-interface.png

The markers are placed where aprs_slides.py places them on the slide "The Main Window" (MARKERS,
in pixels of main-window.png); keep the two in step. Drawn at four times the size and reduced,
so that the circles and numbers are smooth.
"""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
MARKERS = {1: (282, 31), 2: (150, 60), 3: (504, 60), 4: (735, 60), 5: (878, 60), 6: (722, 147), 7: (62, 183),
           8: (808, 183), 9: (678, 210), 10: (712, 246), 11: (785, 307), 12: (592, 337), 13: (545, 600)}
OCHRE, WHITE = (230, 72, 40, 255), (255, 255, 255, 255)
DIAMETER, BORDER, TEXT = 22, 1.5, 12          # pixels of the figure
S = 4                                          # drawing scale

base = Image.open(os.path.join(HERE, "main-window.png")).convert("RGBA")
layer = Image.new("RGBA", (base.width * S, base.height * S), (0, 0, 0, 0))
draw = ImageDraw.Draw(layer)
font = ImageFont.truetype("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf", TEXT * S)
for n, (x, y) in MARKERS.items():
    r = DIAMETER / 2 * S
    draw.ellipse((x * S - r, y * S - r, x * S + r, y * S + r), fill=WHITE)
    r -= BORDER * S
    draw.ellipse((x * S - r, y * S - r, x * S + r, y * S + r), fill=OCHRE)
    draw.text((x * S, y * S), str(n), font=font, fill=WHITE, anchor="mm")
layer = layer.resize(base.size, Image.LANCZOS)
Image.alpha_composite(base, layer).convert("RGB").save(os.path.join(HERE, "..", "fig14-interface.png"))
print("saved fig14-interface.png", base.size)
