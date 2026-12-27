#import <Accelerate/Accelerate.h>
#import <Vision/Vision.h>
#include <math.h>
#include "judge.h"
const float kJudge[JN] = {8.0, 6.0, 3.0, .55, 1.2, 1.15, .65, .4, .35, 2.2};
static float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
// Variance of the Laplacian on a small grey copy: high means crisp edges.
static float crisp(const uint8_t *g, int W, int x0, int y0, int x1, int y1) {
  double s = 0, q = 0;
  int n = 0;
  for (int y = MAX(1, y0); y < y1 - 1; y++)
    for (int x = MAX(1, x0); x < x1 - 1; x++) {
      const uint8_t *p = g + y * W + x;
      int l = 4 * p[0] - p[-1] - p[1] - p[-W] - p[W];
      s += l;
      q += l * l;
      n++;
    }
  if (n < 16)
    return 0;
  double m = s / n;
  return (float)log1p(q / n - m * m);
}

// Measure across and perpendicular to the corners, so a tilted head doesn't look wide-eyed.
static float aperture(VNFaceLandmarkRegion2D *e, VNFaceLandmarkRegion2D *pupil, CGSize box, float *gaze) {
  *gaze = .20f;
  if (e.pointCount < 6)
    return -1;
  const CGPoint *p = e.normalizedPoints;
  double width2 = 0, dx = 0, dy = 0, cx = 0, cy = 0;
  for (NSUInteger i = 0; i < e.pointCount; i++)
    for (NSUInteger j = i + 1; j < e.pointCount; j++) {
      double x = (p[j].x - p[i].x) * box.width, y = (p[j].y - p[i].y) * box.height;
      if (x * x + y * y > width2) {
        width2 = x * x + y * y;
        dx = x;
        dy = y;
        cx = (p[i].x + p[j].x) / 2;
        cy = (p[i].y + p[j].y) / 2;
      }
    }
  if (width2 < 9)
    return -1;
  double lo = 1, hi = -1;
  for (NSUInteger i = 0; i < e.pointCount; i++) {
    double v = ((p[i].y - cy) * box.height * dx - (p[i].x - cx) * box.width * dy) / width2;
    lo = MIN(lo, v);
    hi = MAX(hi, v);
  }
  if (pupil.pointCount) {
    double x = (pupil.normalizedPoints[0].x - cx) * box.width,
           y = (pupil.normalizedPoints[0].y - cy) * box.height;
    double along = (x * dx + y * dy) / width2, across = (y * dx - x * dy) / width2 - (lo + hi) / 2;
    *gaze = (float)hypot(along * 2, across * 3);
  }
  return (float)(hi - lo);
}
// Vision requests can return different subsets or reorder observations.
static VNFaceObservation *nearest(NSArray<VNFaceObservation *> *results, VNFaceObservation *ref) {
  VNFaceObservation *found = nil;
  double best = .35;
  for (VNFaceObservation *candidate in results) {
    CGRect a = candidate.boundingBox, b = ref.boundingBox, c = CGRectIntersection(a, b);
    double overlap = c.size.width * c.size.height /
                     MAX(.00001, MAX(a.size.width * a.size.height, b.size.width * b.size.height));
    if (overlap > best) {
      best = overlap;
      found = candidate;
    }
  }
  return found;
}
void judge(CGImageRef im, Judged *o) {
  @autoreleasepool {
    memset(o, 0, sizeof *o);
    if (!im)
      return;
    size_t iw = CGImageGetWidth(im), ih = CGImageGetHeight(im);
    CGSize sz = CGSizeMake(iw, ih);
    VNImageRequestHandler *h = [[VNImageRequestHandler alloc] initWithCGImage:im options:@{}];
    VNDetectFaceRectanglesRequest *r = [VNDetectFaceRectanglesRequest new];
    NSMutableArray *a = [NSMutableArray arrayWithObject:r];
    VNCalculateImageAestheticsScoresRequest *t = nil;
    if (@available(macOS 15, *)) {
      t = [VNCalculateImageAestheticsScoresRequest new];
      [a addObject:t];
    }
    [h performRequests:a error:nil];
    o->taste = t.results.firstObject
                   ? [(VNImageAestheticsScoresObservation *)t.results.firstObject overallScore]
                   : 0;
    int W = 512, H = (int)MAX(1, 512.0 * ih / iw);
    if (H > 1024) {
      W = MAX(1, (int)(W * 1024.0 / H));
      H = 1024;
    }
    uint8_t *g = calloc(W, H);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef c = CGBitmapContextCreate(g, W, H, 8, W, cs, (CGBitmapInfo)kCGImageAlphaNone);
    CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
    CGContextDrawImage(c, CGRectMake(0, 0, W, H), im);
    CGContextRelease(c);
    CGColorSpaceRelease(cs);
    o->sharp = crisp(g, W, 0, 0, W, H);
    double s = 0;
    long lo = 0, hi = 0;
    for (int i = 0; i < W * H; i++) {
      s += g[i];
      lo += g[i] < 6;
      hi += g[i] > 250;
    }
    s /= W * H;
    o->light = (float)(1 - fabs(s / 255 - .48) * 1.4 - (lo + hi) / (double)(W * H) * .8);
    NSArray<VNFaceObservation *> *fs = [r.results
        sortedArrayUsingComparator:^NSComparisonResult(VNFaceObservation *x, VNFaceObservation *y) {
          double p = x.boundingBox.size.width * x.boundingBox.size.height,
                 q = y.boundingBox.size.width * y.boundingBox.size.height;
          return p > q ? NSOrderedAscending : p < q ? NSOrderedDescending : NSOrderedSame;
        }];
    if (fs.count > JF)
      fs = [fs subarrayWithRange:NSMakeRange(0, JF)];
    if (fs.count) {
      VNDetectFaceLandmarksRequest *l = [VNDetectFaceLandmarksRequest new];
      l.inputFaceObservations = fs;
      VNDetectFaceCaptureQualityRequest *q = [VNDetectFaceCaptureQualityRequest new];
      q.inputFaceObservations = fs;
      [h performRequests:@[ l, q ] error:nil];
      for (NSUInteger i = 0; i < fs.count; i++) {
        JFace *f = &o->f[o->n++];
        VNFaceObservation *v = nearest(l.results, fs[i]) ?: fs[i], *k = nearest(q.results, fs[i]);
        CGRect b = CGRectIntersection(v.boundingBox, CGRectMake(0, 0, 1, 1));
        if (CGRectIsEmpty(b)) {
          o->n--;
          continue;
        }
        f->x = b.origin.x + b.size.width / 2;
        f->y = b.origin.y + b.size.height / 2;
        f->w = b.size.width;
        f->h = b.size.height;
        f->yaw = fs[i].yaw.floatValue;
        f->pitch = fs[i].pitch.floatValue;
        f->roll = fs[i].roll.floatValue;
        f->quality = k.faceCaptureQuality ? k.faceCaptureQuality.floatValue : .4f;
        CGSize box = CGSizeMake(b.size.width * sz.width, b.size.height * sz.height);
        VNFaceLandmarks2D *m = v.landmarks;
        float gl, gr;
        float le = aperture(m.leftEye, m.leftPupil, box, &gl),
              re = aperture(m.rightEye, m.rightPupil, box, &gr);
        f->eyes = le < 0 && re < 0 ? .145f
                  : le < 0         ? re
                  : re < 0         ? le
                                   : MIN(le, re) * .72f + MAX(le, re) * .28f;
        f->gaze = (gl + gr) / 2;
        VNFaceLandmarkRegion2D *u = m.outerLips;
        if (u.pointCount > 6) {
          double x0 = 9, x1 = -9, yl = 0, yr = 0, ym = 0;
          const CGPoint *p = u.normalizedPoints;
          for (NSUInteger j = 0; j < u.pointCount; j++) {
            if (p[j].x < x0) {
              x0 = p[j].x;
              yl = p[j].y;
            }
            if (p[j].x > x1) {
              x1 = p[j].x;
              yr = p[j].y;
            }
            ym += p[j].y / u.pointCount;
          }
          f->smile = clampf((float)(((yl + yr) / 2 - ym) * 9 + (x1 - x0 - .34) * 3), 0, 1);
        }
        f->sharp = crisp(g, W, (int)(b.origin.x * W), (int)((1 - b.origin.y - b.size.height) * H),
                         (int)((b.origin.x + b.size.width) * W), (int)((1 - b.origin.y) * H));
      }
    }
    free(g);
  }
}
static float facing(const JFace *f) {
  float y = f->yaw / .50f, p = f->pitch / .50f, r = f->roll / 1.1f;
  return expf(-(y * y + p * p + r * r * .4f));
}
uint32_t judge_best(const Judged *s, uint32_t n, const float *w, float *score, float (*F)[JN],
                    uint32_t *why) {
  float hi[JN];
  uint32_t most = 0;
  float largest = 0;
  for (uint32_t i = 0; i < n; i++)
    for (uint32_t k = 0; k < s[i].n; k++)
      largest = fmaxf(largest, s[i].f[k].w * s[i].f[k].h);
  // Ignore bystanders much smaller than the main subject.
  float floorArea = fmaxf(.0015f, largest * .10f);
  // An eye that is naturally narrow is still open: compare each photo with the widest eyes in the burst.
  float wide = .16f;
  for (uint32_t i = 0; i < n; i++)
    for (uint32_t k = 0; k < s[i].n; k++)
      if (s[i].f[k].w * s[i].f[k].h >= floorArea)
        wide = fmaxf(wide, s[i].f[k].eyes);
  wide = fminf(wide, .42f);
  for (uint32_t i = 0; i < n; i++) {
    float *f = F[i], area = 0;
    memset(f, 0, sizeof(float) * JN);
    for (uint32_t k = 0; k < s[i].n; k++) {
      const JFace *q = &s[i].f[k];
      float a = q->w * q->h;
      if (a < floorArea)
        continue;
      f[9]++;
      area += a;
      float front = facing(q);
      f[0] += a * front;
      f[1] += a * clampf((q->eyes / wide - .35f) / .45f, 0, 1);
      f[2] += a * (1 - clampf(q->gaze - .07f, 0, .36f) / .36f) * front;
      f[3] += a * q->smile;
      f[4] += a * q->quality;
      f[5] += a * q->sharp;
    }
    if (area > 0)
      for (int j = 0; j < 6; j++)
        f[j] /= area;
    f[6] = s[i].sharp;
    f[7] = s[i].light;
    f[8] = s[i].taste;
    most = MAX(most, (uint32_t)f[9]);
  }
  for (int j = 0; j < JN; j++) {
    hi[j] = -1e9;
    for (uint32_t i = 0; i < n; i++) {
      hi[j] = fmaxf(hi[j], F[i][j]);
    }
  }
  // Sharpness only means something next to its neighbours; the rest are already 0 to 1.
  for (uint32_t i = 0; i < n; i++)
    for (int j = 5; j <= 6; j++)
      F[i][j] = clampf(1 - (hi[j] - F[i][j]) / 1.1f, 0, 1);
  for (uint32_t i = 0; i < n; i++)
    F[i][9] = most ? F[i][9] / most : 0;
  uint32_t best = 0;
  for (uint32_t i = 0; i < n; i++) {
    score[i] = 0;
    for (int j = 0; j < JN; j++)
      if (F[i][9] || j > 5)
        score[i] += w[j] * F[i][j];
    if (score[i] > score[best])
      best = i;
  }
  if (why) {
    float top = .10f;
    *why = 0;
    for (int j = 0; j < JN; j++) {
      if (!most && j < 6)
        continue;
      float mean = 0;
      for (uint32_t i = 0; i < n; i++)
        if (i != best)
          mean += F[i][j] / MAX(1, n - 1);
      float g = w[j] * (F[best][j] - mean);
      if (g > top) {
        top = g;
        *why = j == 0             ? 1
               : j == 1           ? 2
               : j == 2           ? 1
               : j == 3 || j == 4 ? 4
               : j == 5 || j == 6 ? 3
               : j == 9           ? 5
               : j == 8           ? 7
                                  : 6;
      }
    }
  }
  return best;
}
