// Everything Apple-specific that Grain needs. Blood decides; this file only does what it is told.
#pragma once
#include <stddef.h>
#include <stdint.h>
typedef struct {
  float x, y, w, h, u0, v0, u1, v1, r, g, b, a, radius, mix, fx;
  uint32_t kind;
} GrInst; // 64 bytes
typedef struct {
  uint32_t kind, mods, a, b;
  float x, y, dx, dy;
} GrEvent; // 32 bytes
typedef struct {
  float w, h, scale, dt;
  double time;
  uint32_t focused, frames;
  float cpu_ms, gpu_ms;
} GrFrame; // 40 bytes
typedef struct {
  double t;
  uint64_t hash;
  float lat, lon;
  uint32_t w, h, flags, rgb;
  float score;
  uint32_t pad;
} GrAsset; // 48 bytes
typedef struct {
  float u0, v0, u1, v1, w, h;
} GrText;
