#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p out
blood test
clang -fobjc-arc -O3 -Wno-unguarded-availability-new tools/judge_test.m native/judge.m -framework Foundation -framework Vision -framework CoreGraphics -framework ImageIO -framework Accelerate -o out/judge_test
out/judge_test
clang -fobjc-arc -O2 -Wno-deprecated-declarations tools/organizer_test.m -framework AppKit -framework Photos -framework AVFoundation -framework AVKit -framework CoreMedia -o out/organizer_test
out/organizer_test
clang -fobjc-arc -O2 -Wno-deprecated-declarations tools/media_test.m -framework AppKit -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics -framework ImageIO -framework Photos -framework Vision -framework AVFoundation -framework AVKit -framework CoreMedia -framework Accelerate -framework CoreServices -framework UniformTypeIdentifiers -lsqlite3 -o out/media_test
out/media_test
clang -fobjc-arc -O2 -Wno-deprecated-declarations tools/sources_test.m -framework AppKit -framework Metal -framework QuartzCore -framework CoreText -framework CoreGraphics -framework ImageIO -framework Photos -framework Vision -framework AVFoundation -framework AVKit -framework CoreMedia -framework Accelerate -framework CoreServices -framework UniformTypeIdentifiers -lsqlite3 -o out/sources_test
out/sources_test
clang -fobjc-arc -O2 tools/search_test.m -framework Foundation -lsqlite3 -o out/search_test
out/search_test
