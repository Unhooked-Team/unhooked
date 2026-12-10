from real_comps import *
import math
bar=gorge.crop((0,2532,1284,2690)).convert('RGBA')
def bar_card(scale=0.93):
    b=bar.resize((round(bar.width*scale),round(bar.height*scale)),Image.LANCZOS)
    m=Image.new('L',b.size,0); ImageDraw.Draw(m).rounded_rectangle((0,0,b.width-1,b.height-1),radius=48,fill=255); b.putalpha(m); return b
def hero_base():
    c=base(0); d=ImageDraw.Draw(c)
    ic=icon(170); f=font(FB,150); tw=d.textlength('Unhooked',font=f); x=(W-(170+40+tw))/2
    c.alpha_composite(ic,(int(x),205)); d.text((x+210,195),'Unhooked',font=f,fill=INK)
    centered(d,'Take your time back',420,font(FS,74),GREY)
    Phone(c,st,(250,1520),1380,yaw=-30,roll=-9,thick=22,shadow=0.3)
    Phone(c,tl,(1070,1520),1380,yaw=30,roll=9,thick=22,shadow=0.3)
    p=Phone(c,gorge,(W/2,1580),1580,shadow=0.45)
    return c,p
def place_bar(c,y=2250,roll=-2):
    b=bar_card(); x=(W-b.width)//2; soft_shadow(c,b,(x,y),roll=roll); return x,y,b
def gear_xy(x,y,b): return x+b.width*0.5, y+b.height*0.5
def hand(d,cx,cy,rx,ry,col,w):
    pts=[(cx+rx*math.cos(t)*(1+0.04*math.sin(3*t)),cy+ry*math.sin(t)) for t in np.linspace(-0.3,2*math.pi+0.25,90)]
    d.line(pts,fill=col,width=w,joint='curve')

def V1():  # zoomed bar, hand-drawn circle round the gear
    c,p=hero_base(); x,y,b=place_bar(c); d=ImageDraw.Draw(c)
    gx,gy=gear_xy(x,y,b); hand(d,gx,gy-4,105,80,BLUE,9)
    t='Reels was here. Now it’s your Settings'; ft=font(HAND,92); d.text(((W-d.textlength(t,font=ft))/2,2560),t,font=ft,fill=WHITE)
    arrow(d,(W/2+40,2555),(gx+30,gy+80),(110,10),WHITE,8)
    return c
def V2():  # crossed-out Reels icon floating above the gear
    c,p=hero_base(); x,y,b=place_bar(c); d=ImageDraw.Draw(c)
    gx,gy=gear_xy(x,y,b)
    pill=Image.new('RGBA',(230,230),(0,0,0,0)); pd=ImageDraw.Draw(pill)
    pd.ellipse((6,6,224,224),fill=(255,255,255,255)); reels_icon(pd,115,115,56,(150,150,158),10)
    pd.line([(55,175),(175,55)],fill=(255,255,255),width=28); pd.line([(55,175),(175,55)],fill=(225,55,60),width=13)
    soft_shadow(c,pill,(W-300,y-300),roll=8)
    d=ImageDraw.Draw(c); arrow(d,(W-190,y-60),(gx+30,gy-45),(60,-70),BLUE,8)
    t='No Reels button. No Reels feed.'; ft=font(HAND,96); d.text(((W-d.textlength(t,font=ft))/2,2560),t,font=ft,fill=WHITE)
    return c
def check_pill(c,xy,text,roll):
    f=font(FS,58); tw=ImageDraw.Draw(c).textlength(text,font=f); ph=126; pw=round(tw+ph*1.4)
    im=Image.new('RGBA',(pw,ph),(0,0,0,0)); d=ImageDraw.Draw(im)
    d.rounded_rectangle((0,0,pw-1,ph-1),radius=ph//2,fill=(255,255,255,255))
    r=40; cx,cy=ph*0.52,ph/2; d.ellipse((cx-r,cy-r,cx+r,cy+r),fill=B5B)
    d.line([(cx-r*.45,cy),(cx-r*.1,cy+r*.38),(cx+r*.5,cy-r*.35)],fill='white',width=9,joint='curve')
    d.text((ph*0.98,ph/2-37),text,font=f,fill=INK); soft_shadow(c,im,xy,roll=roll)
def V3():  # three check pills
    c,p=hero_base()
    check_pill(c,(40,2180),'No Reels tab',3); check_pill(c,(430,2380),'No Reels feed',-3); check_pill(c,(110,2590),'No Reels on profiles',2)
    return c
def generic_bar(reels):
    w,h=1200,150; im=Image.new('RGBA',(w,h),(255,255,255,255)); d=ImageDraw.Draw(im); col=(30,30,34) if not reels else (110,110,118)
    xs=[120,360,600,840,1080]
    d.polygon([(xs[0]-38,75),(xs[0],38),(xs[0]+38,75),(xs[0]+28,75),(xs[0]+28,112),(xs[0]-28,112),(xs[0]-28,75)],outline=col,width=8)
    d.ellipse((xs[1]-30,45,xs[1]+22,97),outline=col,width=8); d.line([(xs[1]+14,90),(xs[1]+36,112)],fill=col,width=9)
    if reels: reels_icon(d,xs[2],75,36,col,8)
    d.polygon([(xs[3]-38,60),(xs[3]+38,40),(xs[3]+14,112),(xs[3]+2,80)],outline=col,width=8)
    d.ellipse((xs[4]-36,39,xs[4]+36,111),fill=(160,175,200))
    m=Image.new('L',(w,h),0); ImageDraw.Draw(m).rounded_rectangle((0,0,w-1,h-1),radius=48,fill=255); im.putalpha(m); return im
def V4():  # before and after bars
    c,p=hero_base(); d=ImageDraw.Draw(c)
    a=generic_bar(True); da=ImageDraw.Draw(a); da.line([(560,115),(640,35)],fill=(225,55,60),width=12)
    soft_shadow(c,a,(60,2170),roll=-2)
    b=bar_card(0.93); soft_shadow(c,b,(W-b.width-60,2480),roll=2)
    d=ImageDraw.Draw(c); fh=font(HAND,80)
    d.text((150,2345),'Instagram',font=fh,fill=WHITE); arrow(d,(140,2390),(110,2330),(-30,0),WHITE,7)
    t='Unhooked'; x2=W-170-d.textlength(t,font=fh); d.text((x2,2345),t,font=fh,fill=WHITE); arrow(d,(W-150,2370),(W-130,2460),(30,0),WHITE,7)
    return c
outs=[]
for n,fn in [('1',V1),('2',V2),('3',V3),('4',V4)]:
    im=fn().convert('RGB'); im.save(f'/mnt/user-data/outputs/hero-{n}.png'); outs.append(im)
F=font(FB,44); tw,th=440,956; s=Image.new('RGB',(4*tw+3*30+80,th+120),(233,233,238)); d=ImageDraw.Draw(s)
for i,o in enumerate(outs):
    x=40+i*(tw+30); d.text((x,30),f'Option {i+1}',font=F,fill=INK); s.paste(o.resize((tw,th),Image.LANCZOS),(x,100))
s.save('/mnt/user-data/outputs/hero-options.png')
