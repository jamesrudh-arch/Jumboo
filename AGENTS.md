# Mandatory production startup and continuity

This repository's production directive and specifications in `story/STORY_VAULT/` and
`production/governance/` govern the work. Preserve existing assets and work; inspect the current
branch, local changes, remote tip and PR before editing. Work only on the assigned branch.

Before Blender- or Godot-dependent work, read `docs/TOOLCHAIN.md`, recover the exact required
Blender 5.2.5 LTS and Godot 4.7.2 toolchains, and execute
`bash tools/pipeline/toolchain_bootstrap.sh`. A successful version check alone is not sufficient:
the preflight must actually execute the tools, import the project, run the scene and render.
A failure is not a waiver: investigate and attempt the documented recovery routes; report the
actual unresolved result rather than asserting success or substituting another version. Do not
run imports, captures, preflights or suites concurrently against the same Godot project cache.

Read the applicable authoritative story, specifications, asset provenance and acceptance records
before changing content. Research and licence-check existing production assets first. Preserve the
Blender-to-Godot workflow, execute the game and inspect rendered results, and test changes including
negative controls. A data record, numerical gate, screenshot, animation count, or automated mission
sweep alone does not prove a complete, visually acceptable, playable game.

The 21 animation categories in V10 §14.7 are not interchangeable with a count of shipped clips;
see `production/ANIMATION_TRACEABILITY.md`. Required but missing content remains open. Inspect and
listen to dialogue and verify timing and delivery; do not treat a file or nonzero morph weights as
proof. Test the approved iPhone 16 and iPhone 13 mini targets on real devices before claiming device
acceptance. Preserve honest PASS, FAIL, PARTIAL, BLOCKED and UNVERIFIED statuses with execution
and provenance evidence, including what was not tested. Avoid invented provenance or capabilities.

Use `tools/pipeline/verify_clean_clone.sh` for the clean-clone proof and `tools/verify.sh` for the
full regression, from the exact committed state; individual gate runs are not a full-suite pass.
After shared-infrastructure changes rerun affected regression. Document, commit and push completed
work to the current branch, maintaining PR #115; do not claim final acceptance while requirements
remain unverified or blocked. Keep generated temporary output out of the working tree unless it is
intentional evidence.

ALWAYS deliver every build, now and in the future, as one playable link or one complete download containing a single folder. NEVER split it into parts or require the owner to assemble or arrange files. If that isn't possible, stop and explain why.

## Asset reset continuity

Read `production/ASSET_REJECTIONS.json`, `production/ASSET_RESEARCH_REGISTER.md`,
`production/ACCEPTANCE_DECISIONS.md` and the latest run records at startup, in addition
to the authority and toolchain records above. Preserve the remote checkpoint and verified
evidence before deleting anything. Do not equate an unreviewed asset with an approved
asset. Reject by documented file-level evidence, remove rejected assets from active paths,
and record their SHA-256, reason, date and replacement status. Both GitHub acquisition
scripts and `tools/verify.sh` check exact rejected hashes; this does not detect changed
derivatives or visual/source identity. Continue manual provenance and visual review.
The previous asset manifest's generic generator and licence claims are not independent
proof of individual asset provenance. Do not claim a reset, replacement, integration,
or mobile acceptance until actually executed and reviewed.
