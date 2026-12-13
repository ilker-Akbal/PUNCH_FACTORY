"""Original vector-style promotional composition. No gameplay screenshot is fabricated."""
from pathlib import Path
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'store/assets';OUT.mkdir(parents=True,exist_ok=True)
for lang,tagline in [('tr','KES. BİRLEŞTİR. ÜRET.'),('en','CUT. ASSEMBLE. CREATE.')]:
 im=Image.new('RGB',(2048,1000),'#f5f0e2');d=ImageDraw.Draw(im)
 for x in range(30,2048,44):
  for y in range(20,1000,44):d.ellipse((x,y,x+3,y+3),fill='#e7dfcf')
 font=ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf',132)
 small=ImageFont.truetype('C:/Windows/Fonts/arial.ttf',40)
 d.text((128,210),'PUNCH',font=font,fill='#183744');d.text((128,345),'FACTORY',font=font,fill='#183744')
 d.text((138,540),tagline,font=small,fill='#637f80')
 # A stylized punch press, matching the original application icon.
 d.rounded_rectangle((1190,145,1860,850),radius=75,fill='#183744')
 d.rectangle((1290,255,1760,350),fill='#e9f0dc');d.rectangle((1470,340,1580,465),fill='#a7c9be')
 d.rounded_rectangle((1370,440,1680,555),radius=30,fill='#ff8059');d.rectangle((1290,720,1760,780),fill='#e9f0dc')
 for x,color in [(1400,'#bce477'),(1535,'#64cddd')]:d.rounded_rectangle((x,625,x+100,725),radius=15,fill=color)
 im.resize((1024,500),Image.Resampling.LANCZOS).save(OUT/f'feature-{lang}-1024x500.png')
print('Original promotional art rendered; real screenshots are collected separately from the RC APK.')
