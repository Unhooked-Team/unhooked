import numpy as np, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter
P='/mnt/user-data/uploads/panagis/Documents/NoReels/tests/probes/out/'
cc=Image.open(P+'cc-feed.png').convert('RGB'); fd=Image.open(P+'feed.png').convert('RGB')
IB='/usr/share/fonts/opentype/inter/Inter-Bold.otf'; IR='/usr/share/fonts/opentype/inter/Inter-Regular.otf'; IS='/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
f=lambda p,s: ImageFont.truetype(p,s)
def scene(w,h,sky,mid,far,water,seed,sun=True):
    rng=np.random.default_rng(seed); im=Image.new('RGB',(w,h)); d=ImageDraw.Draw(im)
    for y in range(h):
        t=y/h; d.line([(0,y),(w,y)],fill=tuple(int(a+(b-a)*t) for a,b in zip(sky[0],sky[1])))
    if sun: d.ellipse((w*0.62,h*0.18,w*0.62+h*0.16,h*0.34),fill=(255,236,200))
    for col,base,amp in [(far,0.55,0.18),(mid,0.68,0.14)]:
        pts=[(0,h)]; x=0
        while x<=w: pts.append((x,h*base-amp*h*abs(math.sin(x/w*math.pi*rng.uniform(1.5,3)+rng.uniform(0,3))))); x+=w/12
        pts.append((w,h)); d.polygon(pts,fill=col)
    d.rectangle((0,h*0.78,w,h),fill=water)
    for i in range(14):
        y=h*0.8+i*h*0.014; d.line([(w*rng.uniform(0,.5),y),(w*rng.uniform(.5,1),y)],fill=tuple(min(255,c+25) for c in water),width=3)
    return im.filter(ImageFilter.GaussianBlur(1.2))
def avatar(d,box,col,ring=True):
    x0,y0,x1,y1=box
    if ring: d.ellipse(box,outline=(42,110,236),width=7)
    k=14 if ring else 0; d.ellipse((x0+k,y0+k,x1-k,y1-k),fill=col)
out=Image.new('RGB',(1206,2622),'white'); d=ImageDraw.Draw(out)
out.paste(cc.crop((0,0,1206,330)),(0,0))
d.rectangle((60,40,330,150),fill='white'); d.text((150,64),'9:41',font=f(IS,52),fill='black',anchor='mt') if False else d.text((105,58),'9:41',font=f(IS,54),fill='black')
# stories: own circles in Unhooked blue, made-up names
names=['You','maria.k','nikos','lena.art','tom_b']; cols=[(200,200,205),(120,170,230),(230,170,110),(150,200,160),(190,150,210)]
for i,(n,c) in enumerate(zip(names,cols)):
    x=36+i*240; avatar(d,(x,340,x+190,530),c,ring=i>0)
    t=n if len(n)<10 else n[:9]+'…'; d.text((x+95-d.textlength(t,font=f(IR,30))/2,548),t,font=f(IR,30),fill=(40,40,40))
def post_header(y,name,sub,col):
    avatar(d,(36,y+20,132,y+116),col)
    d.text((156,y+26),name,font=f(IB,40),fill=(0,0,0)); d.text((156,y+76),sub,font=f(IR,32),fill=(90,90,90))
    for i in range(3): d.ellipse((1110+i*22,y+66,1122+i*22,y+78),fill=(0,0,0))
post_header(610,'maria.k','Lake Bled, Slovenia',(120,170,230))
out.paste(scene(1206,1000,((150,190,240),(255,205,170)),(70,110,95),(120,150,160),(80,130,170),3),(0,750))
row=fd.crop((0,1960,1206,2050)); out.paste(row,(0,1760))
dr=ImageDraw.Draw(out); dr.rectangle((100,1770,170,1840),fill='white'); dr.text((106,1782),'824',font=f(IS,40),fill='black')
d=dr
d.text((36,1860),'maria.k',font=f(IB,38),fill=(0,0,0)); d.text((36+d.textlength('maria.k ',font=f(IB,38)),1860),'Golden hour by the lake',font=f(IR,38),fill=(0,0,0))
d.text((36,1912),'2 hours ago',font=f(IR,32),fill=(140,140,140))
post_header(1960,'nikos_travels','Santorini',(230,170,110))
out.paste(scene(1206,440,((90,150,230),(190,220,250)),(60,90,130),(140,170,200),(40,100,170),7,sun=False),(0,2100))
bar=cc.crop((0,2390,1206,2622)); out.paste(bar,(0,2390))
d=ImageDraw.Draw(out)
# own profile picture in the bar -> neutral circle
reg=out.crop((1060,2400,1206,2560)); a=np.array(reg).astype(int)
d.rectangle((1030,2395,1206,2560),fill='white'); d.ellipse((1050,2408,1132,2490),fill=(160,175,200))
out.save('feed_clean.png')
