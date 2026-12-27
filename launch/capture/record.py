from pathlib import Path
p=Path('native/bridge.m')
s=p.read_text().replace('    [NSFileManager.defaultManager createDirectoryAtPath:gData','    gData = [NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:@"cache"];\n    [NSFileManager.defaultManager createDirectoryAtPath:gData').replace('    [gWin setFrameAutosaveName:(getenv("GRAIN_DEV") ? @"grain-test" : @"grain")];','').replace('    [gWin makeKeyAndOrderFront:nil];','').replace('[NSApp activateIgnoringOtherApps:YES];','').replace('[NSApp activate];','')
s=s.replace('    gFrames++;',r'''    gFrames++;
    if (getenv("MOV") && gFrames%2==1) {
      [cb waitUntilCompleted];
      size_t w = target.width, h = target.height;
      static uint8_t *px;
      if(!video) {
        char cmd[1200];
        const char *dest = getenv("MOV");
        if (!*dest || strspn(dest,"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/_-") != strlen(dest)) abort();
        snprintf(cmd,1200,"ffmpeg -loglevel error -y -f rawvideo -pix_fmt bgra -s %zux%zu -r 30 -i - -vf scale=1920:-2:flags=lanczos -c:v h264_videotoolbox -b:v 24M -pix_fmt yuv420p %s.mp4",w,h,getenv("MOV"));
        fprintf(stderr,"record %zu x %zu\n",w,h);
        video=popen(cmd,"w");px=malloc(w*h*4);
      }
      [target getBytes:px bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0];
      fwrite(px,1,w*h*4,video);
    }''')
p.write_text(s)
p=Path('native/profile.h')
p.write_text('static FILE *video;\n'+p.read_text().replace('void gr_finish(void) {','void gr_finish(void) { if(video) pclose(video);'))
p=Path('main.blood')
p.write_text(p.read_text().replace('        "rightclick" => { a.take','''        "mousedown" => a.take(Event { kind: 2, x:arg(w,1), y:arg(w,2), a:1 })
        "mouseup" => a.take(Event { kind: 3, x:arg(w,1), y:arg(w,2), a:1 })
        "slide" => a.take(Event { kind: 1, x:arg(w,1), y:arg(w,2), dx:arg(w,1)-a.mx, dy:arg(w,2)-a.my })
        "rightclick" => { a.take'''))
