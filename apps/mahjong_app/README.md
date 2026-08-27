# mahjong_app

Flutter app for Taiwanese Mahjong (Android + iOS + web). Plays locally against
heuristic bots, or over LAN as host/client — see the repo root `AGENTS.md` and
`context/` docs for the full architecture.

## Tile artwork

Tiles render with the face artwork from
[samoheen/mahjong-tiles](https://github.com/samoheen/mahjong-tiles)
(Hong Kong set, public domain CC0), rasterized to 1x/2x/3x PNGs in
`assets/tiles/` by `tool/make_tile_assets.sh`. The tile body is drawn by
`lib/ui/tile_image.dart`. Attribution: `assets/tiles/CREDITS.md`.
