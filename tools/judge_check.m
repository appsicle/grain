// Compares the old pick (overall taste score) with the new one on real bursts. Prints numbers only, never
// pictures.
#import <ImageIO/ImageIO.h>
#include "../native/judge.h"
static int N, OT, NT, OE, NE, FB, SAME, photos, missing, skips;
static double MS;
int main(int c, char **v) {
  @autoreleasepool {
    NSArray *L = [[NSString stringWithContentsOfFile:@(v[1]) encoding:4
                                               error:nil] componentsSeparatedByString:@"\n"];
    NSMutableArray *g = [NSMutableArray new];
    for (NSString *l in L)
      if (l.length)
        [g addObject:[l componentsSeparatedByString:@"\t"]];
    NSLock *k = [NSLock new];
    int step = c > 2 ? atoi(v[2]) : 1;
    NSOperationQueue *Q = [NSOperationQueue new];
    Q.maxConcurrentOperationCount = 4;
    for (size_t gi = 0; gi < g.count; gi += step)
      [Q addOperationWithBlock:^{
        @autoreleasepool {
          NSArray *p = g[gi];
          uint32_t n = (uint32_t)p.count;
          if (!n || n > 512) {
            [k lock];
            skips++;
            [k unlock];
            return;
          }
          Judged s[n];
          BOOL ok = YES;
          CFAbsoluteTime t = CFAbsoluteTimeGetCurrent();
          for (uint32_t i = 0; i < n; i++) {
            CGImageSourceRef q =
                CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:p[i]], NULL);
            CGImageRef im = q ? CGImageSourceCreateImageAtIndex(q, 0, NULL) : NULL;
            if (!im)
              ok = NO;
            judge(im, &s[i]);
            if (im)
              CGImageRelease(im);
            if (q)
              CFRelease(q);
          }
          t = CFAbsoluteTimeGetCurrent() - t;
          if (!ok) {
            [k lock];
            missing++;
            [k unlock];
            return;
          }
          float sc[n], F[n][JN];
          uint32_t why, b = judge_best(s, n, kJudge, sc, F, &why), o = 0;
          for (uint32_t i = 1; i < n; i++)
            if (s[i].taste > s[o].taste)
              o = i;
          [k lock];
          N++;
          photos += n;
          MS += t * 1000 / n;
          if (b == o)
            SAME++;
          if (F[b][9] > 0) {
            FB++;
            float mf = 0, me = 0;
            for (uint32_t i = 0; i < n; i++) {
              mf = fmaxf(mf, F[i][0]);
              me = fmaxf(me, F[i][1]);
            }
            OT += mf - F[o][0] > .2f;
            NT += mf - F[b][0] > .2f;
            OE += me - F[o][1] > .3f;
            NE += me - F[b][1] > .3f;
          }
          [k unlock];
        }
      }];
    [Q waitUntilAllOperationsAreFinished];
    printf("photos %d missing sets %d oversized sets %d\n", photos, missing, skips);
    printf("bursts %d, with faces %d, same pick %d\nfacing score >0.2 below best: old %d, new %d\neye score "
           ">0.3 below best: old %d, new %d\n%.0f ms per photo\n",
           N, FB, SAME, OT, NT, OE, NE, MS / N);
  }
}
