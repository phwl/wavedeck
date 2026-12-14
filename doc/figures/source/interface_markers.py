# Crops the full-screen WaveDeck screenshot (screenshot.png) below the macOS menu bar, writes ui.png and
# callouts.json for the deck, and draws the numbered markers for Figure 13 of the manual.
from PIL import Image, ImageDraw, ImageFont
import json
src=Image.open('screenshot.png').convert('RGB')
TOP=30
im=src.crop((0,TOP,1920,1080)); im.save('ui.png'); W,H=im.size
pts={1:(292,62),2:(150,97),3:(505,97),4:(1117,97),5:(1340,97),6:(712,178),7:(56,214),
     8:(1478,214),9:(500,214),10:(948,254),11:(390,336),12:(1378,294),13:(1010,560)}
pts={k:(x,y-TOP) for k,(x,y) in pts.items()}
json.dump({str(k):[x/W,y/H] for k,(x,y) in pts.items()},open('callouts.json','w'))
S=4; ov=Image.new('RGBA',(W*S,H*S),(0,0,0,0)); d=ImageDraw.Draw(ov); r=19*S
font=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',19*S)
for k,(x,y) in pts.items():
    cx,cy=x*S,y*S
    d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=(0xE6,0x46,0x26,255),outline=(255,255,255,255),width=2*S)
    t=str(k); b=d.textbbox((0,0),t,font=font)
    d.text((cx-(b[0]+b[2])/2,cy-(b[1]+b[3])/2),t,font=font,fill=(255,255,255,255))
out=im.convert('RGBA'); out.alpha_composite(ov.resize((W,H),Image.LANCZOS))
out.convert('RGB').save('../fig14-interface.png')
