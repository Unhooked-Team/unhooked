import sys; sys.path.insert(0,'/home/claude/shots')
from feed import scene
from PIL import Image, ImageDraw, ImageFont
k=1284/1191
src=Image.open('/mnt/user-data/outputs/phone/2-feed-nps.png').convert('RGB'); d=ImageDraw.Draw(src)
I='/usr/share/fonts/opentype/inter/'
f=lambda n,s: ImageFont.truetype(I+n,round(s*k))
K=lambda *v: tuple(round(x*k) for x in v)
W_=(255,255,255)
def disc(cx,cy,r,seed,sky):
    s=scene(round(2*r*k),round(2*r*k),sky,(70,110,95),(120,150,160),(80,130,170),seed)
    m=Image.new('L',s.size,0); ImageDraw.Draw(m).ellipse((0,0,s.width-1,s.height-1),fill=255)
    src.paste(s,(round((cx-r)*k),round((cy-r)*k)),m)
# clock and usage line
d.rectangle(K(100,30,300,110),fill=W_); d.text(K(122,38),'9:41',font=f('Inter-SemiBold.otf',52),fill='black')
d.rectangle(K(460,145,800,205),fill=W_); d.text(K(467,150),'12:04  ·  18 posts',font=f('Inter-SemiBold.otf',38),fill=(70,70,70))
# stories: own pictures, made-up names
skies=[((150,190,240),(255,205,170)),((90,150,230),(190,220,250)),((240,170,140),(255,225,190))]
for i,(cx,name) in enumerate([(440,'mila.sky'),(725,'tom_b'),(1008,'nora.w')]):
    d.ellipse(K(cx-108,477-108,cx+108,477+108),fill=W_); disc(cx,477,100,3+i,skies[i])
    d.rectangle(K(cx-140,615,cx+140,668),fill=W_); t=name; fn=f('Inter-Regular.otf',34)
    d.text((round(cx*k)-d.textlength(t,font=fn)/2,round(620*k)),t,font=fn,fill='black')
# post header
d.rectangle(K(20,710,700,815),fill=W_); disc(78,762,44,9,skies[0])
d.text(K(157,737),'wild.places',font=f('Inter-SemiBold.otf',38),fill='black')
# liked by + caption
d.rectangle(K(30,1870,1180,2150),fill=W_)
disc(68,1905,24,4,skies[1])
fb,fr=f('Inter-SemiBold.otf',36),f('Inter-Regular.otf',36); x=round(108*k); y=round(1883*k)
for t,fn in [('Liked by ',fr),('mila.sky',fb),(' and ',fr),('74.6k others',fb)]:
    d.text((x,y),t,font=fn,fill='black'); x+=d.textlength(t,font=fn)
y=round(1958*k); x=round(46*k)
d.text((x,y),'wild.places',font=fb,fill='black'); x2=x+d.textlength('wild.places ',font=fb)
d.text((x2,y),'Golden hour by the lake. The best',font=fr,fill='black')
d.text((x,y+round(50*k)),'evenings start with the phone in your',font=fr,fill='black')
d.text((x,y+round(100*k)),'pocket.',font=fr,fill='black'); d.text((x+d.textlength('pocket. ',font=fr),y+round(100*k)),'more',font=fr,fill=(140,140,140))
d.text((x,y+round(155*k)),'26 November',font=f('Inter-Regular.otf',32),fill=(130,130,130))
# next post header
d.rectangle(K(20,2195,700,2300),fill=W_); disc(78,2245,44,6,skies[2])
d.text(K(157,2220),'nora.w',font=f('Inter-SemiBold.otf',38),fill='black')
src.save('feed_real.png'); src.resize((428,926)).save('feed_real_s.png')
