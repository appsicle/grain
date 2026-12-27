// Synthetic pairs isolate each priority without using anyone's photos.
#import "../native/judge.h"
#include <assert.h>
static uint32_t pick(Judged a, Judged b) {
  Judged s[] = {a, b};
  float scores[2], f[2][JN];
  return judge_best(s, 2, kJudge, scores, f, NULL);
}
int main(void) {
  Judged a = {.n = 1, .f = {{.w = .25, .h = .31, .eyes = .33, .quality = .7, .sharp = 6}}};
  Judged b = a;
  b.f[0].yaw = .7;
  b.taste = 1;
  b.sharp = 5;
  assert(pick(a, b) == 0);
  b = a;
  b.f[0].gaze = .52;
  b.taste = 1;
  assert(pick(a, b) == 0);
  b = a;
  b.f[0].eyes = .065;
  b.sharp = 8;
  b.taste = 1;
  assert(pick(b, a) == 1);
  b = a;
  b.f[0].sharp = 8;
  assert(pick(a, b) == 1);
  b = a;
  b.n++;
  b.f[1] = (JFace){.w = .012, .h = .015, .yaw = .9};
  assert(pick(a, b) == 0);
  b = a;
  b.n++;
  b.f[1] = a.f[0];
  assert(pick(a, b) == 1);
  a = (Judged){.sharp = 2};
  b = (Judged){.sharp = 5};
  assert(pick(a, b) == 1);
  puts("7 burst comparisons passed");
}
