// Publish the screenshot tour into the repository.
//
// Screenshots are the only honest way to show a change to this game: the code can
// be right and the view can still be a black wall, which is exactly what happened
// to the shop. So each stage ships its screenshots alongside its code, under
// docs/shots/, and they are committed with it.
//
//   node tools/publish-shots.mjs stage5
//
// Reads .shots/tour-*.png (gitignored scratch) and writes docs/shots/<stage>/*.png.

import fs from "node:fs";
import { dirname, resolve, basename } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));
const web = resolve(here, "..");
const from = resolve(web, ".shots");
const stage = process.argv[2] ?? "latest";
const to = resolve(web, "docs/shots", stage);

if (!fs.existsSync(from)) {
  console.error(`no screenshots at ${from} — run tools/capture.mjs first`);
  process.exit(1);
}

const shots = fs
  .readdirSync(from)
  .filter((f) => f.startsWith("tour-") && f.endsWith(".png"))
  .sort();

if (!shots.length) {
  console.error("no tour-*.png in .shots/ — run tools/capture.mjs first");
  process.exit(1);
}

fs.mkdirSync(to, { recursive: true });
const written = [];
for (const f of shots) {
  const name = basename(f);
  fs.copyFileSync(resolve(from, f), resolve(to, name));
  const kb = Math.round(fs.statSync(resolve(to, name)).size / 1024);
  written.push(`${name} (${kb} kB)`);
}

// A page to look at them all, since "open eight files" is not a thing anyone does.
const title = {
  stage5: "Stage 5 — lighting and set dressing",
  stage6: "Stage 6 — M02 content",
};
const gallery = `# ${title[stage] ?? `Screenshots — ${stage}`}

Captured from the built game in headless Chromium, one shot per mission place, in the
order the story visits them. Regenerate with:

    node tools/capture.mjs && node tools/publish-shots.mjs ${stage}

${shots
  .map((f) => {
    const id = f.replace(/^tour-/, "").replace(/\.png$/, "");
    return `## ${id}\n\n![${id}](./${f})\n`;
  })
  .join("\n")}
`;

fs.writeFileSync(resolve(to, "README.md"), gallery);
console.log(`published ${written.length} shots to docs/shots/${stage}/`);
for (const w of written) console.log("  " + w);
