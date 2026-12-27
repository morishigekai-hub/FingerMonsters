#!/usr/bin/env node
// Pulls the townspeople and the four finger-monster figures out of the V2 house model into a small
// Characters.glb, each standing at the origin, so the game can place them on the Lou map's anchors.
//   node tools/extract_characters.mjs FingerMonsters-V2.glb Characters/Characters.glb
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { prune, dedup } from '@gltf-transform/functions';
const [input, output] = process.argv.slice(2);
const WANT = ['Officer', 'Firefighter', 'Shopkeeper', 'Builder', 'Pilot', 'Goober Goblin', 'Lemon', 'Ember', 'Bluebell'];
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS);
const doc = await io.read(input);
const root = doc.getRoot(), scene = root.listScenes()[0];
const found = [];
for (const node of root.listNodes()) {
  if (!WANT.includes(node.getName())) continue;
  const m = node.getWorldMatrix();
  // keep world rotation and scale, drop the position
  const sx = Math.hypot(m[0], m[1], m[2]), sy = Math.hypot(m[4], m[5], m[6]), sz = Math.hypot(m[8], m[9], m[10]);
  const r = [m[0] / sx, m[1] / sx, m[2] / sx, m[4] / sy, m[5] / sy, m[6] / sy, m[8] / sz, m[9] / sz, m[10] / sz];
  const tr = r[0] + r[4] + r[8]; let q;
  if (tr > 0) { const s = Math.sqrt(tr + 1) * 2; q = [(r[5] - r[7]) / s, (r[6] - r[2]) / s, (r[1] - r[3]) / s, s / 4]; }
  else if (r[0] > r[4] && r[0] > r[8]) { const s = Math.sqrt(1 + r[0] - r[4] - r[8]) * 2; q = [s / 4, (r[3] + r[1]) / s, (r[6] + r[2]) / s, (r[5] - r[7]) / s]; }
  else if (r[4] > r[8]) { const s = Math.sqrt(1 + r[4] - r[0] - r[8]) * 2; q = [(r[3] + r[1]) / s, s / 4, (r[7] + r[5]) / s, (r[6] - r[2]) / s]; }
  else { const s = Math.sqrt(1 + r[8] - r[0] - r[4]) * 2; q = [(r[6] + r[2]) / s, (r[7] + r[5]) / s, s / 4, (r[1] - r[3]) / s]; }
  const parent = node.getParentNode(); if (parent) parent.removeChild(node);
  node.setTranslation([0, 0, 0]).setRotation(q).setScale([sx, sy, sz]);
  found.push(node);
}
for (const c of scene.listChildren()) scene.removeChild(c);
const keep = new Set();
const mark = (n) => { keep.add(n); n.listChildren().forEach(mark); };
found.forEach(mark);
for (const n of root.listNodes()) if (!keep.has(n)) n.dispose();
for (const n of found) scene.addChild(n);
for (const a of root.listAnimations()) a.dispose();
await doc.transform(prune(), dedup());
await io.write(output, doc);
console.log('characters:', found.map(n => n.getName()).join(', '));
