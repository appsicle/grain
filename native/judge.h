// Which shot of a burst would you keep? Looks at faces first: turned to the camera, eyes open, sharp.
#pragma once
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#include <stdint.h>
#define JF 8
typedef struct {
  float x, y, w, h, yaw, pitch, roll, eyes, gaze, smile, quality, sharp;
} JFace;
typedef struct {
  uint32_t n;
  float sharp, light, taste;
  JFace f[JF];
} Judged;
// f: 0 facing, 1 eyes, 2 gaze, 3 smile, 4 face quality, 5 face sharpness, 6 picture sharpness, 7 light, 8
// taste, 9 missing people
#define JN 10
void judge(CGImageRef im, Judged *out);
// Compares the shots of one burst. `why` gets the main reason: 0 only choice, 1 facing camera, 2 eyes open, 3
// sharpest, 4 best expression, 5 everyone in frame, 6 best light.
uint32_t judge_best(const Judged *s, uint32_t n, const float *w, float *score, float (*feat)[JN],
                    uint32_t *why);
extern const float kJudge[JN];
