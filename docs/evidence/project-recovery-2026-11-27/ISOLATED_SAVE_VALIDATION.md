# Isolated save validation — 2026-11-27

## Scope and result

This is targeted automated evidence for the save-path isolation work on `arena/ebb627c6-jumboo`. It is **not** an owner acceptance, an uninterrupted human playthrough, a browser qualification, or proof that every possible save path/failure mode is safe.

The Godot 4.7.2 isolated runner creates a unique marked test root before the process starts, redirects `HOME` and `XDG_DATA_HOME`, and snapshots seven hashes from the normal player-save tree. The integrity sentinel is stored beside the normal-save tree (never inside it and never exposed to the Godot test process). Tests run only inside the marked save root or a fresh `xdg-normal` profile. Failed and timed-out roots are retained; successful complete runs are removed only after boundary checks.

## PASS evidence

- `save_paths_check.gd`: path routing, path traversal refusal, atomic save/load/delete, outside-root deletion refusal, and non-recursive in-root symlink deletion all passed. The runner also verified all seven normal-save hashes and the external sentinel were unchanged. Fresh-process normal-profile save/load verification passed. Run `9d4ec0cb028d4e869a3bc2d5db6e1d82`.
- Partial-write interruption: parent timeout/kill was expected; the pre-existing primary test save remained parseable and unchanged, while a partial temporary file was retained inside the isolated root. Seven normal-save hashes and the external sentinel were unchanged. Run `a39110aac5594d43a491e2fd239a0530`; root retained at `/tmp/leverage-godot-test-runs/run-a39110aac5594d43a491e2fd239a0530`.
- Normal-profile persistence: create and verify ran as separate Godot processes under a fresh `xdg-normal` directory; the exact save round-tripped and was removed using the file-scoped API. This validates only that isolated XDG profile, not production-profile compatibility on every platform.
- M01 scripted playthrough/checkpoint test: 29 checks passed, including fresh start, objective ordering, consequences, checkpoint/resume state. Run `22f777bc632b48b988cd56541a0126b4`.
- M02 Collection Route: all 22 scripted checks passed, including route observation, both stops, ledger choice, consequence and campaign save. Run `11ace94da2654fabb96a8f17b0a2dd7a`.
- M02 public-confrontation branch: all scripted checks passed for its alternative outcome. Run `0a2f4ff75383470a8e584ca11495697d`.
- M03 Name in the Wall: both rent and photograph branches, watcher retry, campaign completion, and runtime reload passed in the scripted test. Run `c9ca0acbecfc466daae6acfe9609178b`.
- Mission runtime save/load and campaign data checks passed (including 687 campaign-data checks). Runs `33875ffe9b3d45b18b19c844a4f7c8b2` and `d1f753be89484122b9a0f4f8bc7ff72a`.
- A fresh isolated parent-kill run reached M01 completion, entered M02, wrote the M02 consequence save, and was killed at the deliberate hang. The runner verified the M02 completion state in that test root and unchanged normal-save hashes/external sentinel. Run `09a7034823624146bc878f264ff9563a`; root retained at `/tmp/leverage-godot-test-runs/run-09a7034823624146bc878f264ff9563a`.
- Godot `--check-only` parsed all 48 scripts in `game/tests` with zero failures. The editor headless import/parse run exited successfully without script parse errors.

## Limits / still UNVERIFIED

- The M01→M02 parent-kill evidence ends after the M02 save. It does **not** exercise M03 or prove uninterrupted integrated M01–M03 completion.
- Automated SceneTree tests do not establish real-time playability, visual/audio acceptance, normal human timings, Web browser operation, or Xogot/iPhone compatibility.
- No owner acceptance has been recorded. The existing M01 eight-minute uninterrupted fresh-save human gate remains outstanding.
- No wallet values were activated; any proposed values still require the exact label **NEW DESIGN VALUES — AWAITING OWNER APPROVAL** and owner authorization before production activation or deduction.
- No recovery branches were created/pushed. PR #116 remains OPEN/DRAFT and unmerged. M04 remains frozen; no later mission was started.
