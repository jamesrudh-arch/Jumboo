// Fetch assets from GitHub without cloning the repositories.
//
//   node tools/fetch-assets.mjs            # fetch what isn't here yet
//   node tools/fetch-assets.mjs --dry      # say what it would fetch
//   node tools/fetch-assets.mjs roads fx   # only named groups
//   node tools/fetch-assets.mjs --force    # refetch even if present
//
// Why by-path instead of clone
// ---------------------------
// The CC0 sources worth having are enormous and are mirrors of enormous things:
// the Poly Haven and ambientCG texture collections alone are tens of gigabytes
// across hundreds of repositories, and one of them (the Kenney mirror) is 280 MB of
// zips. Cloning them to take six files each is not a download trick, it is a way to
// fill a disk.
//
// The GitHub API will hand over one file at a time, authenticated, and we have a
// 5,000-request hour. So this tool asks each repository for its tree once, picks the
// few paths it needs by glob, and writes them where the game expects them. The cost
// is about one request per repository plus one per file, and nothing is ever checked
// out that is not used.
//
// What it will not do
// -------------------
// It will not invent a path. Every source is resolved against the repository's real
// tree, and a source whose files are missing is reported as missing rather than
// silently skipped — a build that quietly loses its textures looks like a lighting
// bug three days later.
//
// Every file it writes is recorded in `assets/SOURCES.json` with the repository, the
// commit, the path, the licence and the size, so provenance is a fact in the tree and
// not a claim in a document. Re-running it is safe: it skips what is already correct.

import fs from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");
const ASSETS = resolve(root, "assets");

const args = process.argv.slice(2);
const dry = args.includes("--dry");
const force = args.includes("--force");
const wanted = args.filter((a) => !a.startsWith("--"));

// ---------------------------------------------------------------------------
// The fetch plan.
//
// Each group names a repository, a licence, and the files to take. `pick` is a list
// of { from, to } where `from` is a path or a prefix and `to` is where it lands under
// assets/. A `from` ending in `/` takes the whole directory.
// ---------------------------------------------------------------------------

const PLAN = [
  // ===========================================================================
  // SKY AND LIGHT. These are the single highest-value assets on this list.
  //
  // An HDRI does three jobs at once for the price of one 1.5 MB file: it is the
  // background, it is the only image-based light (so wet tarmac reflects a real sky
  // instead of a flat grey), and its colour temperature sets whether the city reads
  // as 8 a.m. or 8 p.m. Overcast is the right choice for Cinder City — a blue sky
  // makes every surface look like a toy, and an overcast sky puts the drama in the
  // wet ground where this game is set.
  // ===========================================================================
  {
    id: "sky",
    repo: "zuujis-cc0/polyhaven-hdris-streets-and-town",
    licence: "CC0-1.0",
    source: "Poly Haven sky HDRIs (streets and town), mirrored by zuujis-cc0",
    pick: [
      { from: "overcast_industrial_courtyard/", to: "sky/", only: /_1k\.hdr$/, depth: 1 },
      { from: "canary_wharf/", to: "sky/", only: /_1k\.hdr$/, depth: 1 },
      { from: "crosswalk/", to: "sky/", only: /_1k\.hdr$/, depth: 1 },
      { from: "cobblestone_street_night/", to: "sky/", only: /_1k\.hdr$/, depth: 1 },
    ],
  },

  // ===========================================================================
  // THE STREET SURFACE. A road is where a phone game's realism is won or lost,
  // because it is the largest thing on screen and the thing the camera is closest
  // to. Flat colour gives a toy; one albedo, a normal and a roughness map gives an
  // asphalt that goes darker where it is wet and holds a specular highlight along
  // the camber. Three maps per material, 1K, is the whole trick.
  // ===========================================================================
  {
    id: "roads",
    repo: "zuujis-cc0/ambientcg-materials-road",
    licence: "CC0-1.0",
    source: "ambientCG Road materials, mirrored by zuujis-cc0",
    pick: [
      { from: "Road002/1K-JPG/", to: "materials/road-dry/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
      { from: "Road001/1K-JPG/", to: "materials/road-wet/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
      { from: "Road008A/1K-JPG/", to: "materials/road-north/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
    ],
  },
  {
    id: "asphalt",
    repo: "zuujis-cc0/ambientcg-materials-asphalt",
    licence: "CC0-1.0",
    source: "ambientCG Asphalt, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/asphalt/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 3 }],
    maxFiles: 3,
  },
  {
    id: "paving",
    repo: "zuujis-cc0/ambientcg-materials-paving-stones",
    licence: "CC0-1.0",
    source: "ambientCG Paving Stones, mirrored by zuujis-cc0",
    pick: [
      { from: "PavingStones024/1K-JPG/", to: "materials/paving-a/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
      { from: "PavingStones017/1K-JPG/", to: "materials/paving-b/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
      { from: "PavingStones001/1K-JPG/", to: "materials/paving-c/", only: /_(Color|NormalGL|Roughness)\.jpg$/, depth: 1 },
    ],
  },

  // ===========================================================================
  // WHAT THE BUILDINGS ARE MADE OF. A city of untextured boxes reads as a diagram
  // no matter how good the light is. Six families — concrete, brick, render, metal,
  // sign and ground — is enough for every block on the street, because the
  // difference the eye registers at ten metres is which family a surface belongs to,
  // not which individual texture it is.
  // ===========================================================================
  {
    id: "concrete",
    repo: "zuujis-cc0/ambientcg-materials-concrete",
    licence: "CC0-1.0",
    source: "ambientCG Concrete, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/concrete/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 6 }],
    maxFiles: 6,
  },
  {
    id: "brick",
    repo: "zuujis-cc0/ambientcg-materials-bricks",
    licence: "CC0-1.0",
    source: "ambientCG Bricks, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/brick/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 6 }],
    maxFiles: 6,
  },
  {
    id: "facades",
    repo: "zuujis-cc0/ambientcg-materials-facade",
    licence: "CC0-1.0",
    source: "ambientCG Facade, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/facade/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 3 }],
    maxFiles: 3,
  },
  {
    id: "metal",
    repo: "zuujis-cc0/ambientcg-materials-metal-plates",
    licence: "CC0-1.0",
    source: "ambientCG Metal Plates, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/metal/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 3 }],
    maxFiles: 3,
  },
  {
    id: "signs",
    repo: "zuujis-cc0/ambientcg-materials-sign",
    licence: "CC0-1.0",
    source: "ambientCG Sign materials, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/sign/", only: /1K-JPG\/.*_(Color|Roughness)\.jpg$/, depth: 3, limitPerRule: 2 }],
    maxFiles: 2,
  },
  {
    id: "ground",
    repo: "zuujis-cc0/ambientcg-materials-ground",
    licence: "CC0-1.0",
    source: "ambientCG Ground, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/ground/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 3 }],
    maxFiles: 3,
  },
  {
    id: "grass",
    repo: "zuujis-cc0/ambientcg-materials-grass",
    licence: "CC0-1.0",
    source: "ambientCG Grass, mirrored by zuujis-cc0",
    pick: [{ from: "", to: "materials/grass/", only: /1K-JPG\/.*_(Color|NormalGL|Roughness)\.jpg$/, depth: 3, limitPerRule: 3 }],
    maxFiles: 3,
  },

  // ===========================================================================
  // STREET FURNITURE, AT REAL SCALE. These are Poly Haven models: photographed,
  // PBR, correct in millimetres. A hydrant, a road barrier, a manhole, a utility
  // box, a security camera, a wall lamp. Small objects at the right size and the
  // right material are what separate a street from a corridor, and they are cheap.
  // ===========================================================================
  {
    id: "furniture",
    repo: "zuujis-cc0/polyhaven-models-industrial-and-infrastructure",
    licence: "CC0-1.0",
    source: "Poly Haven Industrial & Infrastructure models, mirrored by zuujis-cc0",
    pick: [
      { from: "fire_hydrant/1k/", to: "props/hydrant/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "concrete_road_barrier/1k/", to: "props/barrier/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "water_manhole_cover/1k/", to: "props/manhole/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "utility_box_01/1k/", to: "props/utility-box/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "security_camera_01/1k/", to: "props/security-camera/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "power_box_01/1k/", to: "props/power-box/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "exterior_aircon_unit/1k/", to: "props/aircon/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "WetFloorSign_01/1k/", to: "props/wet-floor-sign/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
    ],
  },
  {
    id: "litprops",
    repo: "zuujis-cc0/polyhaven-models-lighting",
    licence: "CC0-1.0",
    source: "Poly Haven Lighting models, mirrored by zuujis-cc0",
    pick: [
      { from: "industrial_wall_lamp/1k/", to: "props/wall-lamp/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
      { from: "flood_lights/1k/", to: "props/flood-light/", only: /\.(gltf|bin|jpg)$/, depth: 2 },
    ],
  },
  {
    id: "carkit",
    repo: "ETdoFresh/kenney.nl",
    licence: "CC0-1.0",
    source: "Kenney Car Kit (CC0 vehicle models, the traffic fleet)",
    pick: [{ from: "carkit_v1.4/Models/GLTF format/", to: "vehicles/kenney/", only: /\.glb$/, depth: 1 }],
  },

  // ===========================================================================
  // AUDIO: EVERYTHING THE STREET MAKES. The build has no sound effects at all.
  // These are the four Kenney packs that cover a city — footsteps on six surfaces,
  // doors and handles, UI clicks, and impacts for collisions.
  // ===========================================================================
  {
    id: "audio-footsteps",
    repo: "ETdoFresh/kenney.nl",
    licence: "CC0-1.0",
    source: "Kenney Impact Sounds — footsteps",
    pick: [{ from: "kenney_impactsounds/Audio/", to: "audio/foley/", only: /^footstep_(concrete|grass|wood|gravel|snow|carpet)_00[0-4]\.ogg$/, depth: 1 }],
  },
  {
    id: "audio-rpg",
    repo: "ETdoFresh/kenney.nl",
    licence: "CC0-1.0",
    source: "Kenney RPG Audio — doors, handles, cloth, creaks",
    pick: [{ from: "kenney_rpgaudio/Audio/", to: "audio/foley/", only: /^(door(Open|Close)_[1-4]|creak[1-3]|cloth[1-4]|clothBelt[12]?|beltHandle[12])\.ogg$/, depth: 1 }],
  },
  {
    id: "audio-ui",
    repo: "ETdoFresh/kenney.nl",
    licence: "CC0-1.0",
    source: "Kenney Interface Sounds — the phone's own voice",
    pick: [{ from: "kenney_interfacesounds/Audio/", to: "audio/ui/", only: /^(click_00[1-5]|confirmation_00[1-4]|error_00[1-3]|back_00[1-4]|open_00[1-4]|close_00[1-4]|tick_00[1-4]|drop_00[1-4]|bong_001|glitch_00[1-3])\.ogg$/, depth: 1 }],
  },
  {
    id: "audio-impacts",
    repo: "ETdoFresh/kenney.nl",
    licence: "CC0-1.0",
    source: "Kenney Impact Sounds — collisions and glass",
    pick: [{ from: "kenney_impactsounds/Audio/", to: "audio/impact/", only: /^(impactGlass_(light|medium|heavy|broken_00[1-3])|impactMetal_00[0-4]|impactSoft_00[0-4]|impactPlate_00[0-4]|impactWood_00[0-4]|impactTin_00[0-3]|impactMining_00[0-3])\.ogg$/, depth: 1 }],
  },
];

// ---------------------------------------------------------------------------
// Transport.
//
// Node's fetch cannot verify this sandbox's TLS chain, but the `gh` CLI is already
// authenticated and works, so every request goes through it. That is also the reason
// this file has no token handling: `gh` owns the credential, this process never sees
// it. `gh api` with the raw media type writes the file's bytes to stdout, which is
// exactly what a download is.
// ---------------------------------------------------------------------------

function gh(args, opts = {}) {
  return execFileSync("gh", args, {
    maxBuffer: 512 * 1024 * 1024,
    encoding: opts.encoding ?? "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
}

function ghJSON(path) {
  stats.requests += 1;
  const out = gh(["api", path, "-H", "Accept: application/vnd.github+json"]);
  return JSON.parse(out);
}

function ghBytes(repo, path) {
  stats.requests += 1;
  return gh(["api", `repos/${repo}/contents/${path}`, "-H", "Accept: application/vnd.github.raw"], { encoding: "buffer" });
}

const stats = { repos: 0, files: 0, bytes: 0, skipped: 0, missing: [], requests: 0 };

const api = async (path) => ghJSON(path);

/** Every blob in a repo, with size, at one commit. */
async function tree(repo) {
  const info = await api(`/repos/${repo}`);
  const branch = info.default_branch;
  const ref = await api(`/repos/${repo}/git/ref/heads/${branch}`);
  const sha = ref.object.sha;
  const t = await api(`/repos/${repo}/git/trees/${sha}?recursive=1`);
  stats.repos += 1;
  return {
    branch,
    sha,
    files: t.tree.filter((n) => n.type === "blob").map((n) => ({ path: n.path, size: n.size })),
    truncated: t.truncated,
  };
}

async function download(repo, path, dest) {
  if (fs.existsSync(dest) && !force) {
    stats.skipped += 1;
    return fs.statSync(dest).size;
  }
  const buf = ghBytes(repo, path);
  fs.mkdirSync(dirname(dest), { recursive: true });
  fs.writeFileSync(dest, buf);
  stats.files += 1;
  stats.bytes += buf.length;
  return buf.length;
}

const hsize = (n) => (n > 1e6 ? `${(n / 1e6).toFixed(1)} MB` : `${Math.round(n / 1024)} kB`);

async function main() {
  const sources = [];
  const chosen = PLAN.filter((g) => !g.skip && (wanted.length === 0 || wanted.includes(g.id)));
  if (!chosen.length) {
    console.log(`no groups matched. groups: ${PLAN.filter((g) => !g.skip).map((g) => g.id).join(", ")}`);
    return;
  }

  // Group the plan by repo so each tree is fetched once.
  const byRepo = new Map();
  for (const group of chosen) {
    if (!byRepo.has(group.repo)) byRepo.set(group.repo, []);
    byRepo.get(group.repo).push(group);
  }

  for (const [repo, groups] of byRepo) {
    let t;
    try {
      t = await tree(repo);
    } catch (err) {
      console.error(`  ! ${repo}: ${err.message}`);
      stats.missing.push(`${repo}: tree unavailable`);
      continue;
    }
    console.log(`\n${repo} @ ${t.sha.slice(0, 8)} — ${t.files.length} files${t.truncated ? " (truncated)" : ""}`);

    for (const group of groups) {
      let taken = 0;
      for (const rule of group.pick) {
        const depth = rule.depth ?? Infinity;
        const matches = t.files.filter((f) => {
          if (rule.from && !f.path.startsWith(rule.from)) return false;
          // Everything below matches on the path *relative to `from`*, because that is
          // the part the rule is describing. Matching the absolute path instead is how
          // the first version of this silently took nothing from the Kenney mirror.
          const rel = f.path.slice(rule.from.length);
          if (!rel) return false;
          if (!rule.only.test(rel)) return false;
          if (rule.depth !== undefined && rel.split("/").length > rule.depth) return false;
          return true;
        }).sort((a, b) => a.path.localeCompare(b.path));

        const limit = group.maxFiles ?? Infinity;
        // `limitPerRule` caps a single rule. It is what keeps a rule that globs a
        // whole family of materials — concrete has forty variants — from taking all
        // forty when three would do, while still letting a later rule add more.
        const perRule = rule.limitPerRule ?? Infinity;
        for (const f of matches.slice(0, Math.min(perRule, Math.max(0, limit - taken)))) {
          const rel = f.path.slice(rule.from.length);
          const dest = join(ASSETS, rule.to, rel);
          if (dry) {
            console.log(`    would fetch ${hsize(f.size)} ${f.path} -> assets/${rule.to}${rel}`);
          } else {
            try {
              const got = await download(repo, f.path, dest);
              taken += 1;
              process.stdout.write(`    ${hsize(got)}  assets/${rule.to}${rel}\n`);
            } catch (err) {
              console.error(`    ! ${f.path}: ${err.message}`);
              stats.missing.push(`${repo}/${f.path}`);
              continue;
            }
          }
          if (!dry) {
            sources.push({
              asset: `assets/${rule.to}${rel}`,
              repo,
              commit: t.sha,
              path: f.path,
              licence: group.licence,
              source: group.source,
              bytes: f.size,
            });
          }
        }
        if (!matches.length) {
          stats.missing.push(`${repo} :: ${rule.from || "*"} ${rule.only}`);
          console.error(`    ! no file matched ${rule.from || "*"} ${rule.only}`);
        }
      }
      console.log(`  ${group.id}: ${taken} file(s)`);
    }
  }

  if (dry) { console.log("\ndry run — nothing written"); return; }

  // Provenance, merged rather than replaced, so a partial run does not erase the
  // record of a previous one.
  const manifestPath = join(ASSETS, "SOURCES.json");
  let manifest = { generated: null, sources: [] };
  if (fs.existsSync(manifestPath)) {
    try { manifest = JSON.parse(fs.readFileSync(manifestPath, "utf8")); } catch { /* start over */ }
  }
  const byAsset = new Map(manifest.sources.map((s) => [s.asset, s]));
  for (const s of sources) byAsset.set(s.asset, s);
  manifest.generated = new Date().toISOString();
  manifest.sources = [...byAsset.values()].sort((a, b) => a.asset.localeCompare(b.asset));
  fs.writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`);

  console.log(`\n${stats.files} file(s), ${hsize(stats.bytes)}, ${stats.skipped} already present, ${stats.requests} requests`);
  if (stats.missing.length) {
    console.log(`\n${stats.missing.length} source(s) did not resolve:`);
    for (const m of stats.missing) console.log(`  - ${m}`);
    process.exitCode = 2;
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
