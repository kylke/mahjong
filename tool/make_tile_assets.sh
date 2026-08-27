#!/usr/bin/env bash
#
# make_tile_assets.sh — regenerate the tile PNG assets used by the app.
#
# Source: https://github.com/samoheen/mahjong-tiles (Hong Kong set, CC0 /
# public domain). Downloads the 42 tile SVGs and rasterizes them into
# apps/mahjong_app/assets/tiles/ at 1x/2.0x/3.0x densities for Flutter's
# resolution-aware asset loading. Tiles are 5:7 (300x420 viewBox), rendered
# at 60x84 / 120x168 / 180x252. PNGs are palette-quantized (PNG8) to keep
# the bundle small; the art is flat so this is visually lossless.
#
# Usage: tool/make_tile_assets.sh
# Requires: curl, rsvg-convert, magick (ImageMagick 7).
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
assets="$root/apps/mahjong_app/assets/tiles"
svg_base="https://raw.githubusercontent.com/samoheen/mahjong-tiles/master/hongkong/svg"
doc_base="https://raw.githubusercontent.com/samoheen/mahjong-tiles/master"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$assets/2.0x" "$assets/3.0x"

# samoheen source filename → asset basename (ASCII, engine-semantic).
map_list='
01-white-dragon bai
02-green-dragon fa
03-red-dragon zhong
04-east-wind E
05-south-wind S
06-west-wind W
07-north-wind N
08-characters-1 m1
09-characters-2 m2
10-characters-3 m3
11-characters-4 m4
12-characters-5 m5
13-characters-6 m6
14-characters-7 m7
15-characters-8 m8
16-characters-9 m9
17-circles-1 p1
18-circles-2 p2
19-circles-3 p3
20-circles-4 p4
21-circles-5 p5
22-circles-6 p6
23-circles-7 p7
24-circles-8 p8
25-circles-9 p9
26-bamboos-1 s1
27-bamboos-2 s2
28-bamboos-3 s3
29-bamboos-4 s4
30-bamboos-5 s5
31-bamboos-6 s6
32-bamboos-7 s7
33-bamboos-8 s8
34-bamboos-9 s9
35-spring spring
36-summer summer
37-autumn autumn
38-winter winter
39-plum plum
40-orchid orchid
41-chrysanthemum chrysanthemum
42-bamboo bamboo
'

for tool in curl rsvg-convert magick; do
  command -v "$tool" >/dev/null 2>&1 || {
    echo "missing tool: $tool" >&2
    exit 1
  }
done

while read -r src name; do
  [ -n "$src" ] || continue
  curl -sf "$svg_base/$src.svg" -o "$tmp/$src.svg"
  for spec in "1:$assets:60:84" "2:$assets/2.0x:120:168" "3:$assets/3.0x:180:252"; do
    IFS=':' read -r _ dir w h <<< "$spec"
    rsvg-convert -w "$w" -h "$h" "$tmp/$src.svg" -o "$tmp/$name.$w.png"
    magick "$tmp/$name.$w.png" -dither None -colors 255 "PNG8:$dir/$name.png"
  done
  echo "ok: $src -> $name.png"
done <<< "$map_list"

curl -sf "$doc_base/LICENSE.md" -o "$assets/LICENSE.md"
echo "done: $(ls "$assets"/*.png | wc -l) tiles x 3 densities"