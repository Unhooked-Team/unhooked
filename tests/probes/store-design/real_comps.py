import sys; sys.path.insert(0,'/home/claude/shots')
from lib import *
import panorama
from PIL import Image, ImageDraw
P='/mnt/user-data/outputs/phone/'; k=1284/1191
def fix_clock(path):
    im=Image.open(path).convert('RGB'); d=ImageDraw.Draw(im)
    bg=im.getpixel((40,70)); d.rectangle((100,30,330,120),fill=bg)
    d.text((132,41),'9:41',font=font('/usr/share/fonts/opentype/inter/Inter-SemiBold.otf',56),fill='black'); return im
feed=screen('feed_real.png'); gorge=screen('feed_gorge.png'); chat=screen('chat_clean.png'); st=fix_clock(P+'3-settings.png'); sf=fix_clock(P+'4-settings-feed.png'); tl=fix_clock(P+'5-time-limits.png')
rem=screen('/home/claude/store/raw/post-reminder-1-fifty.png'); safe=screen('/home/claude/store/raw/safety.png')
K=lambda *v: tuple(round(x*k) for x in v)
LEVELS=[1980,1750,1900,1980,2000,1850,1950]
big,_=panorama.wave_set(7,LEVELS)
WHITE=(255,255,255)
def base(i): return panorama.panel(big,i).copy()
def note(c,i,xy,text,size=104):
    d=ImageDraw.Draw(c); col=WHITE if xy[1]>LEVELS[i]-30 else GREY
    d.text(xy,text,font=font(HAND,size),fill=col); return d,col

def p1():
    c=base(0); d=ImageDraw.Draw(c)
    ic=icon(170); f=font(FB,150); tw=d.textlength('Unhooked',font=f); x=(W-(170+40+tw))/2
    c.alpha_composite(ic,(int(x),205)); d.text((x+210,195),'Unhooked',font=f,fill=INK)
    centered(d,'Take your time back',420,font(FS,74),GREY)
    Phone(c,st,(250,1560),1420,yaw=-30,roll=-9,thick=22,shadow=0.3)
    Phone(c,tl,(1070,1560),1420,yaw=30,roll=9,thick=22,shadow=0.3)
    p=Phone(c,gorge,(W/2,1640),1640,shadow=0.45)
    t='No Reels, just your people'; fh=font(HAND,132); d=ImageDraw.Draw(c); tx=(W-d.textlength(t,font=fh))/2
    d.text((tx,2620),t,font=fh,fill=WHITE)
    gx,gy=p.pt(*K(595,2410)); arrow(d,(tx+40,2640),(gx-60,gy+50),(-150,-30),WHITE,9)
    return c
def p2():
    c=base(1)
    headline(c,[[('Your feed,',0)],[('without the ',0),('Reels',1)]],230,140,INK,'underline',BLUE)
    Phone(c,feed,(560,1600),1900,yaw=-20,roll=7,thick=30,shadow=0.32)
    d=ImageDraw.Draw(c); clock(d,1120,2380,115,WHITE)
    ft=font(HAND,100); s='more time for you'; d.text((W-60-d.textlength(s,font=ft),2590),s,font=ft,fill=WHITE)
    return c
def p3():
    c=base(3)
    headline(c,[[('You choose',0)],[('what to ',0),('hide',1)]],230,140,INK,'underline',BLUE)
    Phone(c,sf,(W/2+120,1660),1850,yaw=14,roll=3,thick=24,shadow=0.3)
    kc=card(sf,K(57,640,1135,1045),0.95); soft_shadow(c,kc,(20,1180),roll=-3)
    d,col=note(c,3,(90,2600),'switch on = hidden')
    return c
def p4():
    c=base(4)
    headline(c,[[('Track and ',0),('reduce',1)],[('your scrolling',0)]],230,132,INK,'underline',BLUE)
    Phone(c,tl,(W/2+130,1620),1800,yaw=12,roll=3,thick=22,shadow=0.3)
    kc=card(tl,K(57,1525,1135,1672),1.0); soft_shadow(c,kc,(30,1820),roll=-3)
    d,col=note(c,4,(110,2600),'you set the limit')
    arrow(d,(420,2590),(330,2080),(-90,0),col,9)
    return c
def p5():
    c=base(5)
    headline(c,[[('A nudge when',0)],[('it’s ',0),('enough',1)]],230,140,INK,'underline',BLUE)
    Phone(c,rem,(W/2-110,1640),1850,yaw=-14,roll=-3,thick=24,shadow=0.3)
    d,col=note(c,5,(700,2600),'you pick when',100)
    return c
def p6():
    c=base(6)
    headline(c,[[('Nothing',1),(' is',0)],[('collected',0)]],230,140,INK,'underline',BLUE)
    Phone(c,safe,(W/2+110,1640),1850,yaw=14,roll=3,thick=24,shadow=0.3)
    d,col=note(c,6,(90,2600),'no ads, no tracking, open source',92)
    return c
def pchat():
    c=base(2)
    headline(c,[[('Your messages',0)],[('stay',1),(' right here',0)]],230,140,INK,'underline',BLUE)
    Phone(c,chat,(W/2-110,1640),1850,yaw=-14,roll=-3,thick=24,shadow=0.3)
    t='just your chats'; ft=font(HAND,100); x=W-70-ImageDraw.Draw(c).textlength(t,font=ft)
    d,col=note(c,2,(x,2600),t,100)
    return c
if __name__=='__main__':
    outs=[]
    for i,fn in enumerate([p1,p2,pchat,p3,p4,p5,p6]):
        im=fn().convert('RGB'); assert im.size==(W,H); im.save(f'/mnt/user-data/outputs/unhooked-A-{i+1}.png'); outs.append(im); print(i+1)
    gap=40; s=Image.new('RGB',(7*440+6*gap//3,956),(233,233,238))
    for i,o in enumerate(outs): s.paste(o.resize((440,956),Image.LANCZOS),(i*(440+gap//3),0))
    s.save('/mnt/user-data/outputs/unhooked-A-draft-set.png')
