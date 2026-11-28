# Screenshots

Every stage ships screenshots of the built game, so the work can be judged by
looking at it rather than by trusting a claim in a commit message.

| Stage | What it shows | Page |
| --- | --- | --- |
| 5 | Lighting and set dressing: the shop, market, van, dock and alley are furnished and lit | [stage5](./stage5/README.md) |

Regenerate any of these from a checkout:

```bash
cd game_web
npm run serve &            # the game needs real HTTP, not file://
node tools/capture.mjs     # drives a headless browser round every mission place
node tools/publish-shots.mjs stage5
```

`tools/capture.mjs` teleports the player to each place **from the mission's own
place table**, waits for the smoothed camera to actually arrive, and only then
takes the picture. An earlier version slept for a fixed time and produced nine
identical photographs of the spawn point.
