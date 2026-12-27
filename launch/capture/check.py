from PIL import Image
for w in [1440,390]:
 images=[Image.open(f'capture/fly{w}-{t}.jpg') for t in [0,14,25,36,48,61,73,85,100]]
 tw=419 if w==1440 else 174
 th=round(images[0].height*tw/w); grid=Image.new('RGB',(tw*3,th*3))
 for i,img in enumerate(images):
  grid.paste(img.resize((tw,th)),(i%3*tw,i//3*th))
 grid.save(f'capture/flow{w}.jpg',quality=88)
