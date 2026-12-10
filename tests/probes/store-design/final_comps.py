"""Unhooked App Store screenshots, style A: 7 panels on one continuous wave."""
import sys, math; sys.path.insert(0,'/home/claude/shots')
from lib import *
import panorama
from PIL import Image, ImageDraw
P='/mnt/user-data/outputs/phone/'; k=1284/1191
K=lambda *v: tuple(round(x*k) for x in v)
IS='/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
def fix_clock(path):
    im=Image.open(path).convert('RGB'); d=ImageDraw.Draw(im)
    bg=im.getpixel((40,70)); d.rectangle((100,30,330,120),fill=bg)
    d.text((132,41),'9:41',font=font(IS,56),fill='black'); return im
feed=screen('feed_real.png'); gorge=screen('feed_gorge.png'); chat=screen('chat_clean.png'); nudge=screen('nudge_clean.png')
st=fix_clock(P+'3-settings.png'); sf=fix_clock(P+'4-settings-feed.png'); tl=fix_clock(P+'5-time-limits.png')
safe=screen('/home/claude/store/raw/safety.png')
LEVELS=[1980,1750,1900,1980,2000,1850,1950]
big,_=panorama.wave_set(7,LEVELS)
WHITE=(255,255,255)
def base(i): return panorama.panel(big,i).copy()
def note(c,i,xy,text,size=104):
    d=ImageDraw.Draw(c); col=WHITE if xy[1]>LEVELS[i]-30 else GREY
    d.text(xy,text,font=font(HAND,size),fill=col); return d,col
def right_note(c,i,y,text,size=100):
    ft=font(HAND,size); x=W-70-ImageDraw.Draw(c).textlength(text,font=ft); return note(c,i,(x,y),text,size)
def chip(c,xy,text,glyph,roll):
    """A small white stat chip with a blue glyph."""
    f=font(FS,56); tw=ImageDraw.Draw(c).textlength(text,font=f); ph=120; pw=round(tw+ph*1.35)
    im=Image.new('RGBA',(pw,ph),(0,0,0,0)); d=ImageDraw.Draw(im)
    d.rounded_rectangle((0,0,pw-1,ph-1),radius=ph//2,fill=(255,255,255,255))
    cx,cy,r=ph*0.52,ph/2,34
    if glyph=='clock':
        d.ellipse((cx-r,cy-r,cx+r,cy+r),outline=B5B,width=8); d.line([(cx,cy),(cx,cy-20)],fill=B5B,width=8); d.line([(cx,cy),(cx+15,cy+7)],fill=B5B,width=8)
    elif glyph=='posts':
        for o in (0,10): d.rounded_rectangle((cx-28,cy-22+o-10,cx+28,cy+26-10+o),radius=8,outline=B5B,width=7)
    elif glyph=='icon':
        im.alpha_composite(icon(84),(round(cx-42),round(cy-42)))
    else:
        d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=B5B); d.line([(cx-r*.45,cy),(cx-r*.1,cy+r*.38),(cx+r*.5,cy-r*.35)],fill='white',width=8,joint='curve')
    d.text((ph*0.98,ph/2-35),text,font=f,fill=INK); soft_shadow(c,im,xy,roll=roll)

def p1():  # hero, option 2
    c=base(0); d=ImageDraw.Draw(c)
    ic=icon(170); f=font(FB,150); tw=d.textlength('Unhooked',font=f); x=(W-(170+40+tw))/2
    c.alpha_composite(ic,(int(x),205)); d.text((x+210,195),'Unhooked',font=f,fill=INK)
    centered(d,'Take your time back',420,font(FS,74),GREY)
    Phone(c,st,(250,1520),1380,yaw=-30,roll=-9,thick=22,shadow=0.3)
    Phone(c,tl,(1070,1520),1380,yaw=30,roll=9,thick=22,shadow=0.3)
    Phone(c,gorge,(W/2,1580),1580,shadow=0.45)
    bar=gorge.crop((0,2532,1284,2690)).convert('RGBA'); s=0.93
    b=bar.resize((round(bar.width*s),round(bar.height*s)),Image.LANCZOS)
    m=Image.new('L',b.size,0); ImageDraw.Draw(m).rounded_rectangle((0,0,b.width-1,b.height-1),radius=b.height//2,fill=255); b.putalpha(m)
    bx,by=(W-b.width)//2,2250; soft_shadow(c,b,(bx,by),roll=-2); gx,gy=bx+b.width/2,by+b.height/2
    pill=Image.new('RGBA',(230,230),(0,0,0,0)); pd=ImageDraw.Draw(pill)
    pd.ellipse((6,6,224,224),fill=(255,255,255,255)); reels_icon(pd,115,115,56,(150,150,158),10)
    pd.line([(55,175),(175,55)],fill=(255,255,255),width=28); pd.line([(55,175),(175,55)],fill=(225,55,60),width=13)
    soft_shadow(c,pill,(W-300,by-300),roll=8)
    d=ImageDraw.Draw(c); arrow(d,(W-190,by-60),(gx+30,gy-45),(60,-70),BLUE,8)
    t='No Reels button. No Reels feed.'; ft=font(HAND,96); d.text(((W-d.textlength(t,font=ft))/2,2560),t,font=ft,fill=WHITE)
    return c
def p2():
    c=base(1)
    headline(c,[[('Your feed,',0)],[('without the ',0),('Reels',1)]],230,140,INK,'underline',BLUE)
    Phone(c,feed,(560,1600),1900,yaw=-20,roll=7,thick=30,shadow=0.32)
    chip(c,(W-830,1180),'Suggested posts hidden','check',-4)
    chip(c,(W-500,1340),'Ads hidden','check',3)
    d=ImageDraw.Draw(c); clock(d,1120,2380,115,WHITE)
    right_note(c,1,2590,'more time for you')
    return c
def p3():
    c=base(2)
    headline(c,[[('Your messages stay',0)],[('right here',1)]],230,130,INK,'underline',BLUE)
    Phone(c,chat,(W/2-110,1640),1850,yaw=-14,roll=-3,thick=24,shadow=0.3)
    chip(c,(W-850,2050),'No swiping into Reels','check',4)
    right_note(c,2,2600,'just your chats')
    return c
def p4():
    c=base(3)
    headline(c,[[('You',1),(' choose',0)],[('what to hide',0)]],230,140,INK,'underline',BLUE)
    p=Phone(c,sf,(W/2+120,1660),1850,yaw=14,roll=3,thick=24,shadow=0.3)
    kc=tight_card(sf,K(57,640,1135,1045),0.95,radius=60); soft_shadow(c,kc,(20,1930),roll=-3)
    tx,ty=p.pt(*K(105,745)); arrow(ImageDraw.Draw(c),(150,1930),(tx-20,ty),(-150,-60),BLUE,9)
    note(c,3,(90,2600),'switch on = hidden')
    return c
def p5():
    c=base(4)
    headline(c,[[('Track and ',0),('reduce',1)],[('your scrolling',0)]],230,132,INK,'underline',BLUE)
    Phone(c,tl,(W/2+130,1620),1800,yaw=12,roll=3,thick=22,shadow=0.3)
    a=tight_card(tl,K(40,1510,1150,1690),0.92); soft_shadow(c,a,(30,1760),roll=-3)
    b=tight_card(tl,K(40,2150,1150,2325),0.92); soft_shadow(c,b,(170,2110),roll=2)
    d,col=note(c,4,(110,2600),'you set the limits')
    return c
def p6():
    c=base(5)
    headline(c,[[('A nudge when',0)],[('it’s enough',0)]],230,140,INK)
    Phone(c,nudge,(W/2+110,1640),1850,yaw=14,roll=3,thick=24,shadow=0.3)
    chip(c,(40,1080),'40 min today','clock',-4); chip(c,(70,1310),'75 posts','posts',3)
    note(c,5,(90,2600),'you pick when',100)
    return c
def p7():
    c=base(6)
    headline(c,[[('Nothing',1),(' is',0)],[('collected',0)]],230,140,INK,'underline',BLUE)
    Phone(c,safe,(W/2+110,1640),1850,yaw=14,roll=3,thick=24,shadow=0.3)
    kc=tight_card(safe,(60,1300,1260,1940),0.82,radius=60); soft_shadow(c,kc,(30,1500),roll=-3)
    chip(c,(50,2170),'Made by a student','icon',3)
    note(c,6,(90,2600),'no ads, no tracking, open source',92)
    return c
if __name__=='__main__':
    outs=[]
    for i,fn in enumerate([p1,p2,p3,p4,p5,p6,p7]):
        im=fn().convert('RGB'); assert im.size==(W,H); im.save(f'/mnt/user-data/outputs/unhooked-A-{i+1}.png'); outs.append(im); print(i+1)
    g=13; s=Image.new('RGB',(7*440+6*g,956),(233,233,238))
    for i,o in enumerate(outs): s.paste(o.resize((440,956),Image.LANCZOS),(i*(440+g),0))
    s.save('/mnt/user-data/outputs/unhooked-A-draft-set.png')
