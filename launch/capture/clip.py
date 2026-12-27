from pathlib import Path
p=Path('native/bridge.m')
s=p.read_text().replace('#include "bridge.h"','#include "bridge.h"\nstatic void drawMovie(uint8_t*,size_t,size_t);').replace('fwrite(px,1,w*h*4,video);','drawMovie(px,w,h);fwrite(px,1,w*h*4,video);')
s+='''
static void drawMovie(uint8_t *bg,size_t width,size_t height){
  if(!movie || !movie.player || !movie.isReadyForDisplay)return;
  static AVPlayerItemVideoOutput *output;
  static CVPixelBufferRef prev;
  if(!output){
    output=[[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA)}];
    [movie.player.currentItem addOutput:output];
  }
  CMTime time=movie.player.currentTime;
  if([output hasNewPixelBufferForItemTime:time]){
    CVPixelBufferRef px=[output copyPixelBufferForItemTime:time itemTimeForDisplay:nil];
    if(px){if(prev)CVPixelBufferRelease(prev);prev=px;}
  }
  if(!prev)return;
  CVPixelBufferLockBaseAddress(prev,kCVPixelBufferLock_ReadOnly);
  size_t row=CVPixelBufferGetBytesPerRow(prev), iw=CVPixelBufferGetWidth(prev),ih=CVPixelBufferGetHeight(prev);
  uint8_t *src=CVPixelBufferGetBaseAddress(prev);
  NSRect box=movie.frame;
  int ox=box.origin.x*2,oy=box.origin.y*2,w=box.size.width*2,h=box.size.height*2;
  for(int y=0;y<h;y++)if(y+oy>=0 && y+oy<height) {
    uint32_t *line=(uint32_t*)(src+(y*ih/h)*row);
    uint32_t *dest=(uint32_t*)(bg+4*(y+oy)*width);
    for(int x=0;x<w;x++)if(x+ox>=0 && x+ox<width)dest[x+ox]=line[x*iw/w];
  }
  CVPixelBufferUnlockBaseAddress(prev,kCVPixelBufferLock_ReadOnly);
}
'''
p.write_text(s)
p=Path('package.blood')
p.write_text(p.read_text().replace('"CoreMedia",','"CoreMedia", "CoreVideo",'))
p=Path('night/list.tsv')
