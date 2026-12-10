# Governance — locked production authority

Per **Locked Master §1 ("What locked means")**, the controlling specification is kept here as a pristine,
read-only copy with its SHA-256 recorded after copying into the repository. These files must not be edited in
place (they are `chmod a-w`). Amendments require a change proposal with exact section, reason, evidence,
dependencies and impact, plus explicit user approval where canon, scope, budget, platform or quality is
affected.

## Recorded at commit time

| Document | SHA-256 | Role |
|---|---|---|
| `LEVERAGE_CINDER_CITY_LOCKED_MASTER_PRODUCTION_SPEC.html` | `5d8cd99792f074815d5a8a02494f9f4a9f97ae8e9725d5ca58b9e74080e52691` | Controlling authority (v1.0, 10 Dec 2026) |
| `LEVERAGE_CINDER_CITY_V10_IMPLEMENTATION_ENCYCLOPEDIA_COMPANION.html` | `86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f` | Canon, 48 dossiers, interludes, endings, systems |
| `LEVERAGE_CINDER_CITY_R1.6_COMPLETE_ASSET_FIRST_PRODUCTION_DIRECTIVE.html` | `cc6cb8d5ef79f4e22f57ea0909679fa7063389a4c8c07ba28b2e0c801eda3d22` | Assets, research catalogue, 66-run roadmap |

## Provenance verification performed

The master embeds the V10 and R1.6 sources base64-inline and **declares** the SHA-256 of each in its §17.
Decoding those embedded documents and hashing them reproduces the declared values **exactly** — both match.
This confirms the three documents in this directory are the same lineage, not a paraphrase or a stale copy:

```
declared V10   86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f
actual   V10   86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f   MATCH
declared R1.6  cc6cb8d5ef79f4e22f57ea0909679fa7063389a4c8c07ba28b2e0c801eda3d22
actual   R1.6  cc6cb8d5ef79f4e22f57ea0909679fa7063389a4c8c07ba28b2e0c801eda3d22   MATCH
```

## Authority hierarchy (§1) — applied, in order

1. Explicit user decisions and authorisations in current project history.
2. This locked unified master, including its binding additions and conflict resolutions.
3. V10 for canon, mission dossiers, interludes, endings, gameplay/system architecture.
4. R1.6 for asset/tool research, source/licence requirements, methodology, 66-run baseline.
5. Verified repository state and accepted evidence — **cannot rewrite canon or requirements**.
6. Agent reports, plans and claims — **untrusted until independently checked**.

## Conflict resolutions that bind this branch (§1)

- The Z.ai clean-slate action was authorised **in its own project boundary** and has already occurred.
  **No further wipe or restart.** Arena and Z.ai are separate environments: their commits, branches and
  reports are never mixed.
- The user's own standing instructions (in project history) remain highest authority. Notably: no primitive
  or generic substitute for researched assets, and both Blender and Godot mandatory.
- Blender 5.2.5 LTS, Godot 4.7.2 stable, GDScript-only runtime remain the targets.
- 66 runs and seven runs per district are **minimum planning baselines, not maximum scope**.
- §13.4: the R23–R29 pilots are **Z.ai-reported and unverified here**. They are not to be promoted to PASS
  without independent evidence, and this repository does not contain them (§ see `production/runs/`).

## Not to be done

Do not create a competing roadmap, master prompt or parallel source of truth. The single authoritative
machine-readable roadmap is `production/roadmap/MASTER_ROADMAP_STATUS.json` (with its `.html` view).
