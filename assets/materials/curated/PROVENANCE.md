# The curated material set

Ten ambientCG materials, 2K PBR (colour + normal GL + roughness), CC0, pulled from the
`zuujis-cc0` GitHub mirror because ambientCG's own site is not reachable from this
environment. Every original is on ambientcg.com and this mirror carries a SHA-256 manifest
per file.

| Material | What it is for |
|---|---|
| `Asphalt001` `Asphalt002` `Asphalt003` | road surface, three wear levels |
| `Concrete012` `Concrete013` | plain and board-formed concrete facades |
| `Concrete016` `Concrete021` | rough-cast and stained concrete |
| `Bricks023` `Bricks026` | two brick bonds, for older frontage |
| `PavingStones001` | kerb-side pavement |

**31% of the folder is redundant repo weight** — 131 MB for 30 files. The game needs the
2K set, so it stays, but a 1K runtime set is the next thing to add.

## Why the 2K set matters

Marcus's whole pass-one failure was that 63 pixels of eye data existed and no amount of
shading could invent more. These materials are the opposite: 2048 px of measured surface.

## Licence

CC0 1.0 Universal. No attribution required. Source: ambientcg.com.

## Re-encode

The originals are ambientCG's own JPGs at quality ~95. They were re-saved once at q86,
progressive, which took the folder from 136.9 MB to 31.6 MB — **a 77% cut with the pixel
dimensions unchanged at 2048 px**. For albedo and roughness that is invisible; for normal
maps it is worth checking at extreme grazing angles before shipping, which is noted as an
open item in `docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md`.
