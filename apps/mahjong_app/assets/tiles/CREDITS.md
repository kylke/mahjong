# Tile artwork credits

Tile face artwork: [samoheen/mahjong-tiles](https://github.com/samoheen/mahjong-tiles)
— Hong Kong set, public domain (CC0 1.0). See `LICENSE.md`.

The SVGs were rasterized to 1x / 2.0x / 3.0x PNGs by
`tool/make_tile_assets.sh` (regenerate with that script). Original source
files map to the bundled asset basenames as follows:

| Asset | Source file | Asset | Source file |
|---|---|---|---|
| `bai` | 01-white-dragon | `p4` | 20-circles-4 |
| `fa` | 02-green-dragon | `p5` | 21-circles-5 |
| `zhong` | 03-red-dragon | `p6` | 22-circles-6 |
| `E` | 04-east-wind | `p7` | 23-circles-7 |
| `S` | 05-south-wind | `p8` | 24-circles-8 |
| `W` | 06-west-wind | `p9` | 25-circles-9 |
| `N` | 07-north-wind | `s1` | 26-bamboos-1 |
| `m1` | 08-characters-1 | `s2` | 27-bamboos-2 |
| `m2` | 09-characters-2 | `s3` | 28-bamboos-3 |
| `m3` | 10-characters-3 | `s4` | 29-bamboos-4 |
| `m4` | 11-characters-4 | `s5` | 30-bamboos-5 |
| `m5` | 12-characters-5 | `s6` | 31-bamboos-6 |
| `m6` | 13-characters-6 | `s7` | 32-bamboos-7 |
| `m7` | 14-characters-7 | `s8` | 33-bamboos-8 |
| `m8` | 15-characters-8 | `s9` | 34-bamboos-9 |
| `m9` | 16-characters-9 | `spring` | 35-spring |
| `p1` | 17-circles-1 | `summer` | 36-summer |
| `p2` | 18-circles-2 | `autumn` | 37-autumn |
| `p3` | 19-circles-3 | `winter` | 38-winter |
| | | `plum` | 39-plum |
| | | `orchid` | 40-orchid |
| | | `bamboo` | 42-bamboo |
| | | `chrysanthemum` | 41-chrysanthemum |

The tile body (ivory face, border, shadow) is drawn by the app
(`lib/ui/tile_image.dart`); the source artwork is the face only.