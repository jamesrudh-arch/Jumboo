// Khronos glTF-Validator runner. R1.6 1.4 and 1.7 step 5 require every final GLB to pass the Khronos
// validator, not a hand-rolled header check.
const fs = require('fs');
const path = require('path');
const validator = require('/tmp/gltfval/node_modules/gltf-validator');

const files = process.argv.slice(2);
(async () => {
  let worst = 0;
  const rows = [];
  for (const f of files) {
    const data = new Uint8Array(fs.readFileSync(f));
    const r = await validator.validateBytes(data, {
      uri: path.basename(f),
      maxIssues: 200,
    });
    const issues = r.issues;
    rows.push({
      file: f,
      bytes: data.length,
      errors: issues.numErrors,
      warnings: issues.numWarnings,
      infos: issues.numInfos,
      hints: issues.numHints,
      version: r.info && r.info.version,
      messages: (issues.messages || []).slice(0, 6).map(m =>
        `${m.severity === 0 ? 'ERROR' : m.severity === 1 ? 'WARN' : 'INFO'}: ${m.code} ${m.message} @${m.pointer}`),
    });
    worst = Math.max(worst, issues.numErrors);
  }
  for (const row of rows) {
    console.log(`GLBVAL ${row.file} bytes=${row.bytes} v=${row.version} errors=${row.errors} warnings=${row.warnings} infos=${row.infos}`);
    for (const m of row.messages) console.log(`    ${m}`);
  }
  console.log(`GLBVAL SUMMARY files=${rows.length} errors=${rows.reduce((a, b) => a + b.errors, 0)} warnings=${rows.reduce((a, b) => a + b.warnings, 0)}`);
  console.log(worst === 0 ? 'GLBVAL RESULT PASS' : 'GLBVAL RESULT FAIL');
  process.exit(worst === 0 ? 0 : 1);
})();
