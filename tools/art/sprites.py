from PIL import Image,ImageDraw,ImageChops
import os
A='./';T=''
HUE=dict(black=0,ice=0,holo=.07,cobalt=-.12,ruby=.17)
for t in HUE:
    m=Image.open(T+t+'_app.png').convert('RGBA');W,H=m.size;k=Image.new('L',(W,H));q=Image.new('L',(1224*4,652*4));ImageDraw.Draw(q).rounded_rectangle((0,0,q.width-1,q.height-1),104,fill=255);k.paste(q.resize((2448,1304),Image.LANCZOS),(56,164));m.putalpha(ImageChops.multiply(m.getchannel('A'),ImageChops.invert(k)));m.save(A+t+'_shell.png')
    s=Image.open(T+t+'_sprites.png').convert('RGBA');o=Image.new('RGBA',(1200,580))
    for i in range(5):x=(70+i*140)*2;o.paste(s.crop((x-110,30,x+110,250)).resize((240,240),Image.LANCZOS),(i*240,0))
    for i in range(6):x=(62+i*120)*2;o.paste(s.crop((x-108,532,x+108,748)).resize((200,200),Image.LANCZOS),(i*200,380))
    b=Image.open(T+'bead.png').convert('RGBA').resize((130,130),Image.LANCZOS)
    if HUE[t]:
        h,sa,v=Image.merge('RGB',b.split()[:3]).convert('HSV').split();h=h.point(lambda x,d=int(HUE[t]*256):(x+d)%256);c=Image.merge('HSV',(h,sa,v)).convert('RGB');c.putalpha(b.getchannel('A'));b=c
    o.paste(b,(0,245));o.save(A+t+'_parts.png')
import os
