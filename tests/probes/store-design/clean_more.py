import sys; sys.path.insert(0,'/home/claude/shots')
from feed import scene
from PIL import Image, ImageDraw, ImageFont
k=1284/1191; P='/mnt/user-data/outputs/phone/'
I='/usr/share/fonts/opentype/inter/'
f=lambda n,s: ImageFont.truetype(I+n,round(s*k))
K=lambda *v: tuple(round(x*k) for x in v)
W_=(255,255,255)
skies=[((150,190,240),(255,205,170)),((90,150,230),(190,220,250)),((240,170,140),(255,225,190)),((120,160,210),(230,200,240))]
def disc(src,cx,cy,r,seed,sky):
    s=scene(round(2*r*k),round(2*r*k),sky,(70,110,95),(120,150,160),(80,130,170),seed)
    m=Image.new('L',s.size,0); ImageDraw.Draw(m).ellipse((0,0,s.width-1,s.height-1),fill=255)
    src.paste(s,(round((cx-r)*k),round((cy-r)*k)),m)
def top(d,usage):
    d.rectangle(K(100,30,330,110),fill=W_); d.text(K(152,38),'9:41',font=f('Inter-SemiBold.otf',52),fill='black')
    d.rectangle(K(460,145,800,205),fill=W_); d.text(K(467,150),usage,font=f('Inter-SemiBold.otf',38),fill=(70,70,70))
def stories(src,d):
    for i,(cx,name) in enumerate([(440,'mila.sky'),(725,'tom_b'),(1008,'nora.w')]):
        d.ellipse(K(cx-108,477-108,cx+108,477+108),fill=W_); disc(src,cx,477,100,3+i,skies[i])
        d.rectangle(K(cx-140,615,cx+140,668),fill=W_); fn=f('Inter-Regular.otf',34)
        d.text((round(cx*k)-d.textlength(name,font=fn)/2,round(620*k)),name,font=fn,fill='black')
    d.rectangle(K(1165,350,1191,610),fill=W_)   # the half circle at the right edge
# ---- the gorge feed (usinterior)
src=Image.open(P+'9-feed-interior.png').convert('RGB'); d=ImageDraw.Draw(src)
top(d,'12:04  ·  18 posts'); stories(src,d)
d.rectangle(K(15,700,700,825),fill=W_); disc(src,78,762,46,11,skies[3])
d.text(K(157,737),'trail.notes',font=f('Inter-SemiBold.otf',38),fill='black')
d.rectangle(K(30,2270,1191,2345),fill=W_)
fb,fr=f('Inter-SemiBold.otf',36),f('Inter-Regular.otf',36); x=round(46*k); y=round(2283*k)
d.text((x,y),'trail.notes',font=fb,fill='black'); d.text((x+d.textlength('trail.notes ',font=fb),y),'Autumn over the gorge, no rush today.',font=fr,fill='black')
src.save('feed_gorge.png')
# ---- the chat
src=Image.open(P+'7-chat.png').convert('RGB'); d=ImageDraw.Draw(src)
top(d,'12:10  ·  18 posts')
d.rectangle(K(170,240,900,370),fill=W_); disc(src,222,297,45,5,skies[2])
d.text(K(290,250),'Alex Morgan',font=f('Inter-SemiBold.otf',42),fill='black')
fa=f('Inter-SemiBold.otf',42); d.text((round(290*k)+d.textlength('Alex Morgan',font=fa)+round(16*k),round(254*k)),'›',font=fa,fill=(150,150,150))
d.text(K(290,310),'alex.morgan',font=f('Inter-Regular.otf',32),fill=(120,120,120))
d.rectangle(K(0,384,1191,445),fill=W_)
for cy in (878,1560,2040): d.ellipse(K(40,cy-42,126,cy+42),fill=W_); disc(src,83,cy,39,5,skies[2])
fs=f('Inter-Regular.otf',32)
d.rectangle(K(600,960,1130,1010),fill=W_); t='You replied to Alex'; d.text((round(1123*k)-d.textlength(t,font=fs),round(967*k)),t,font=fs,fill=(110,110,110))
d.rectangle(K(150,1300,700,1350),fill=W_); d.text(K(165,1308),'Alex replied to you',font=fs,fill=(110,110,110))
src.save('chat_clean.png')
for n in ('feed_gorge','chat_clean'):
    Image.open(n+'.png').resize((428,926)).save(n+'_s.png')
