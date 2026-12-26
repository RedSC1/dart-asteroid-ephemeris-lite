// Run against a single JS Lite workspace after npm ci.
import assert from 'node:assert/strict';
import { readFileSync, realpathSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [root, flag] = process.argv.slice(2);
if (!root || root.startsWith('-') || (flag && flag !== '--check')) {
  throw new Error('Usage: node tool/generate_js_positions.mjs <js-lite-root> [--check]');
}
const manifest = resolve(root, 'packages/asteroids/package.json');
const local = createRequire(manifest);
const coreFile = local.resolve('js-ephemeris-lite/package.json');
assert.equal(realpathSync(coreFile), realpathSync(resolve(root, 'package.json')),
  'The asteroid package must resolve the Earth model from this workspace. Run npm ci there.');
const core = local(coreFile);
const minor = local(manifest);
assert.equal(minor.version, core.version, 'Use matching JS Lite versions');
const { ASTEROID, asteroidHeliocentricPosition, asteroidGeocentricPosition } =
  await import(pathToFileURL(local.resolve('asteroid-ephemeris-lite')));
const dates = [625295, 1000000, 1721425.5, 2451545, 2500000, 2700000, 2816795];
const bodies = Object.values(ASTEROID);
assert.equal(new Set(bodies).size, 9);
const rows = bodies.flatMap(body => dates.map(jdTT => ({
  body, jdTT,
  heliocentric: asteroidHeliocentricPosition(body, jdTT),
  geocentricFast: asteroidGeocentricPosition(body, jdTT, 'fast'),
  geocentricAccurate: asteroidGeocentricPosition(body, jdTT, 'accurate'),
})));
for (const row of rows) {
  for (const v of [row.heliocentric, row.geocentricFast, row.geocentricAccurate]) {
    assert.ok(v.length === 3 && v.every(Number.isFinite));
  }
}
const generatedBy = [minor, core].map(p => p.name + '@' + p.version).join(' + ');
const output = new URL('../test/fixtures/js-public-positions.json', import.meta.url);
const text = JSON.stringify({ generatedBy, rows }, null, 2) + '\n';
if (flag === '--check') {
  if (readFileSync(output, 'utf8') !== text) throw new Error('Stale JS position fixture');
} else {
  writeFileSync(output, text);
}
console.log(generatedBy, rows.length, 'position samples');
