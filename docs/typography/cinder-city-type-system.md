# Cinder City type system — integrated candidate for review

**Stage:** Typography (roadmap stage 3). **Implementation:** integrated in game UI. **Approval:** pending owner review; this does not mark the art-direction stage approved or complete.

## Decisions

- **Inter Variable** is the interface and reading face: objective copy, dialogue, evidence counts, controls, captions, menus and long-form text. `fontTools` verified the bundled font maps precomposed Ẹ/Ọ/Ṣ and lowercase ṣ used in Yoruba names; the Bebas display font is intentionally limited to short English display labels, not localized story text.
- **Bebas Neue Regular** is reserved for short display labels: mission identifiers and speaker names. Its condensed uppercase forms give hierarchy without making paragraphs harder to read. It is not used for instructions or body copy.
- Both fonts are already in `game/assets/fonts/`; their adjacent `Inter-OFL.txt` and `BebasNeue-OFL.txt` carry the SIL Open Font License. No network asset or new font dependency was introduced.
- The global interface baseline is 20 logical pixels. Mission objective/evidence/health text uses at least 18; contextual prompts use 22; dialogue uses 22; cinematic subtitle lines use 30, speaker labels 24, and the optional hint 18. The current project viewport and iPhone landscape simulation still require real-device review; these are logical sizes, not a claim about physical-point rendering.

## Integration

- `game/themes/leverage_theme.tres` sets Inter as the project-wide Godot UI font.
- `game/project.godot` selects that theme.
- `game/scripts/hud.gd` applies Bebas Neue to the protected M01 mission heading and sets explicit HUD/prompt sizes.
- `game/scripts/mission_hud.gd` applies Bebas Neue to mission/speaker headings, readable Inter-derived sizes to objectives and dialogue, and minimum target height to choice buttons.
- `game/scripts/dialogue_ui.gd` applies the same speaker/body pairing and 56-pixel minimum height to M01 decision buttons while preserving the existing decision wiring.
- `game/scripts/cinematic_subtitles.gd` uses the same display/body pairing and increases the subtitle/hint hierarchy.

## Asset provenance

- Inter Variable: `game/assets/fonts/Inter-Variable.ttf`; SHA-256 `29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031`; license text `game/assets/fonts/Inter-OFL.txt`.
- Bebas Neue Regular: `game/assets/fonts/BebasNeue-Regular.ttf`; SHA-256 `08e4623805102d819f58601e46e345648846075e363b2ceb23313c2d1c83ec73`; license text `game/assets/fonts/BebasNeue-OFL.txt`.

## Acceptance boundary and evidence

This is integrated in the actual game theme and HUD/subtitle code. The genuine font specimen is `docs/previews/typography/cinder-city-type-system.png` (1440×900), rendered from the exact bundled TTF files with `tools/render_typography_specimen.py`; it is a type specimen, **not** a screenshot of the running game. The font/resource test and GDScript grammar parse passed with exit 0; outputs are in `docs/evidence/stage3-typography/type-system-resource-tests.txt` and `type-system-visual-validation.txt`. The current checkout does not contain the previously built Godot executable, so the new scene/theme integration has not been engine-imported or runtime-tested in this turn. Engine render review and owner acceptance remain required before promoting stage 3 to approved. Physical Xogot/iPhone review remains reserved for the owner. Retain the pairing as a reviewable candidate, not silent approval.
