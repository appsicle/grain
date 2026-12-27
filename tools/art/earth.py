import numpy as np
from PIL import Image,ImageFilter
Image.MAX_IMAGE_PIXELS=None
S=(4096,2048);R=lambda f,m='RGB':np.asarray(Image.open(f).convert(m).resize(S,Image.LANCZOS),np.float32)/255
d=R('earth-blue-marble.jpg');w=R('earth-water.png','L');t=R('earth-topology.png','L');c=R('earth_clouds_1024.png','L');n=R('earth_lights_2048.png','L')
if w[1024-100,int((0-30+180)/360*4096)]<.5:w=1-w   # mid Atlantic must be water
gx=np.roll(t,-2,1)-np.roll(t,2,1);gy=np.roll(t,-2,0)-np.roll(t,2,0);sh=np.clip(1+(-gx*3.2-gy*3.2),.55,1.6);land=(1-w)[...,None];d=d*(1-land)+np.clip(d*sh[...,None],0,1)*land
u=np.asarray(Image.fromarray((d*255).astype('uint8')).filter(ImageFilter.UnsharpMask(1.6,70,1)),np.float32)
Image.fromarray(u.astype('uint8')).save('earth.jpg',quality=90)
Image.fromarray((np.stack([w,c,n],2)*255).clip(0,255).astype('uint8')).save('earthdata.jpg',quality=88)
print('ok')
