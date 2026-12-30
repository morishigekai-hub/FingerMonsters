#!/usr/bin/env node
// Makes the Quest version of a Finger Monsters house model.
//
//   node tools/quest_map.mjs HouseLou/Model/House-Lou.glb.zst HouseLou/Model/House-Lou-Quest.glb
//
// What it does, so a new map from Blender can go through the same steps:
//  1. Drops the outdoor ground cover (about 2 million triangles of grass nobody sees from indoors).
//  2. Gently simplifies the densest meshes (ferns, ballast, studs, window boxes, flower borders) and any other
//     mesh over 12,000 triangles, keeping as much detail as the Quest 3 can draw smoothly.
//  3. Merges the remaining still scenery into one mesh per collection and material, so the headset draws
//     hundreds of things instead of thousands.
// Items (FM0001_...), doors (... • lever), Lou, water, foam, ducks, the spawn and resident anchors, the train,
// the Snap City vehicles, the crane and anything the animation moves keep their own nodes and names,
// because HouseLou/house.gd and the game find them by name.
import { readFileSync, writeFileSync } from 'node:fs';
import { NodeIO } from '@gltf-transform/core';
import { ALL_EXTENSIONS } from '@gltf-transform/extensions';
import { weld, dedup, prune, compactPrimitive } from '@gltf-transform/functions';
import { MeshoptSimplifier } from 'meshoptimizer';
import { decompress } from 'fzstd';

const [input, output] = process.argv.slice(2);
if (!input || !output) { console.error('usage: node quest_map.mjs <map.glb or map.glb.zst> <out.glb>'); process.exit(1); }

// ---- the rules (edit these when a new map adds things) ----
const DROP = ['Ground cover'];
const RATIO = { 'Fern': 0.4, 'Track bed': 0.35, 'Stud course': 0.5, 'Window box': 0.25, 'Water margin': 0.5, 'Chippings': 0.4, 'Flower border': 0.35 };
const DENSE = 12000, DENSE_RATIO = 0.6, ERROR = 0.001;   // error is a fraction of each mesh's size
const RULE_ERROR = 0.012, LEAF_RATIO = 0.4;
// meshes that get no collision (same list as house.gd)
const NO_COLLISION = ['Lettering', 'Ground cover', 'Flower border', 'Wall print', 'Runner • stitched', 'Fern •', 'Water margin', 'Plant •', 'Spruce', 'Track bed', 'Stud course', 'Reading lights', 'Ceiling', 'Crown •', 'Shelf labels', 'Lamp pool', 'Bumper trim', 'Side seam', 'Sisal', 'Lap siding', 'Flowers', 'Roof •', 'Brick chimney', 'Standing seam', 'Piped upholstery', 'Lost marbles', 'Lou • cushion stitching', 'Pins •', 'Kitchen • glazed', 'Window • six', 'Bed wall •', 'Desk • school', 'Midnight', 'Night sky', 'Window box'];
// whole collections that stay as they are, so the game can move them
const KEEP_COLLECTIONS = [/Snap City • moving props/, /North Line • rolling stock/, /Open doors/];
const KEEP_NAMES = [/^FM\d{4}/, /• lever/, /^Lou • master/, /^Water •/, /^Foam •/, /^Duck •/, /^Resident_/, /^Spawn_/, /^Crane •/, /^Construction • crane/, /^Locomotive/, /carriage/i];

const startsAny = (name, list) => list.some(p => name.startsWith(p));
let bytes = readFileSync(input);
if (input.endsWith('.zst')) bytes = Buffer.from(decompress(new Uint8Array(bytes)));
const io = new NodeIO().registerExtensions(ALL_EXTENSIONS).registerDependencies({ 'meshopt.simplifier': MeshoptSimplifier });
const doc = await io.readBinary(new Uint8Array(bytes));
const root = doc.getRoot();
await MeshoptSimplifier.ready;
const tris = () => { let n = 0; for (const node of root.listNodes()) { const m = node.getMesh(); if (m) for (const p of m.listPrimitives()) { const ix = p.getIndices(); n += (ix ? ix.getCount() : p.getAttribute('POSITION').getCount()) / 3; } } return n; };
const before = { tris: tris(), meshes: root.listNodes().filter(n => n.getMesh()).length };

// ---- which nodes must stay separate ----
const keep = new Set();
const animated = new Set();
for (const anim of root.listAnimations()) for (const ch of anim.listChannels()) if (ch.getTargetNode()) animated.add(ch.getTargetNode());
for (const skin of root.listSkins()) for (const j of skin.listJoints()) animated.add(j);
const sceneRoot = root.listScenes()[0].listChildren()[0];
const collectionOf = new Map();
const mark = (node) => { keep.add(node); for (const c of node.listChildren()) mark(c); };
const visit = (node, collection) => {
  collectionOf.set(node, collection);
  const name = node.getName();
  if (KEEP_NAMES.some(r => r.test(name)) || animated.has(node) || node.getSkin()) { mark(node); }
  for (const c of node.listChildren()) visit(c, collection);
};
for (const top of sceneRoot.listChildren()) {
  visit(top, top.getName());
  if (KEEP_COLLECTIONS.some(r => r.test(top.getName()))) mark(top);
}

// ---- 1. drop, 2. simplify ----
let dropped = 0;
for (const node of root.listNodes()) {
  const m = node.getMesh(); if (!m || keep.has(node)) continue;
  if (startsAny(node.getName(), DROP)) { node.setMesh(null); dropped++; }
}
await doc.transform(weld());
// Topology-keeping simplification stalls on flat-shaded low-poly meshes (every face has its own
// vertices), so when it falls well short of the target, the sloppy simplifier finishes the job.
const reduce = (prim, ratio, error, sloppy = true) => {
  const ix = prim.getIndices(), before = ix.getCount();
  const raw = prim.getAttribute('POSITION').getArray();
  const P = raw instanceof Float32Array ? raw : Float32Array.from(raw);
  const I = Uint32Array.from(ix.getArray());
  const target = Math.max(3, Math.floor(before * ratio / 3) * 3);
  let [res] = MeshoptSimplifier.simplify(I, P, 3, target, error, ['Permissive']);
  if (sloppy && res.length > target * 1.4) [res] = MeshoptSimplifier.simplifySloppy(I, P, 3, null, target, error * 4);
  if (res.length >= 3 && res.length < before) { ix.setArray(P.length / 3 > 65535 ? res : Uint16Array.from(res)); compactPrimitive(prim); }
  stat.cut += (before - prim.getIndices().getCount()) / 3;
};
const stat = { cut: 0 };
const done = new Set();
for (const node of root.listNodes()) {
  const m = node.getMesh(); if (!m || done.has(m) || node.getSkin() || animated.has(node)) continue;
  if (m.listPrimitives().some(p => p.listTargets().length)) continue;
  done.add(m);
  const name = node.getName();
  const rule = Object.keys(RATIO).find(p => name.startsWith(p));
  const decor = startsAny(name, NO_COLLISION);
  for (const prim of m.listPrimitives()) {
    if (prim.getMode() !== 4 || !prim.getIndices()) continue;
    const n = prim.getIndices().getCount() / 3;
    const leaf = /^Leaf/.test(prim.getMaterial()?.getName() || '');
    if (rule) reduce(prim, RATIO[rule], RULE_ERROR);
    else if (leaf && n > 1500) reduce(prim, LEAF_RATIO, RULE_ERROR);
    else if (decor && n > 3000) reduce(prim, DENSE_RATIO, ERROR * 2);
    else if (n > (keep.has(node) ? 4000 : DENSE)) reduce(prim, DENSE_RATIO, ERROR, false);
  }
}

// ---- 3. merge still scenery per room, material look and collision ----
// Materials that differ only in colour share one material; each vertex carries its colour instead.
const groups = new Map();
const SEM = ['POSITION', 'NORMAL', 'TEXCOORD_0', 'TEXCOORD_1'];
const ROOMS = [['Bedroom 1', 0, 4.3, -10, -5.8], ['Bedroom 2', 4.3, 8.6, -10, -5.8], ['Bedroom 3', 8.6, 12.9, -10, -5.8], ['Hall', 0, 12.9, -5.8, -4.2], ['Living room', 0, 5.4, -4.2, 0], ['Kitchen', 5.4, 9.9, -4.2, 0], ['Bathroom', 9.9, 12.9, -4.2, 0]];
const roomOf = (node) => {
  const m = node.getMesh(); let lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
  for (const p of m.listPrimitives()) { const a = p.getAttribute('POSITION'); const mn = a.getMin([]), mx = a.getMax([]); for (let i = 0; i < 3; i++) { lo[i] = Math.min(lo[i], mn[i]); hi[i] = Math.max(hi[i], mx[i]); } }
  const w = node.getWorldMatrix(), c = [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, (lo[2] + hi[2]) / 2];
  const x = w[0] * c[0] + w[4] * c[1] + w[8] * c[2] + w[12], y = w[1] * c[0] + w[5] * c[1] + w[9] * c[2] + w[13], z = w[2] * c[0] + w[6] * c[1] + w[10] * c[2] + w[14];
  if (y > 2.45) return 'Ceiling';
  const r = ROOMS.find(([, x0, x1, z0, z1]) => x >= x0 && x < x1 && z >= z0 && z < z1);
  return r ? r[0] : 'Outside';
};
const r2 = (v) => Math.round(v * 100) / 100;
const lookOf = (mat) => {
  if (!mat) return 'plain';
  const tex = (t) => t ? root.listTextures().indexOf(t) : -1;
  return JSON.stringify([tex(mat.getBaseColorTexture()), tex(mat.getNormalTexture()), tex(mat.getMetallicRoughnessTexture()), tex(mat.getEmissiveTexture()), tex(mat.getOcclusionTexture()),
    mat.getAlphaMode(), mat.getAlphaMode() === 'MASK' ? mat.getAlphaCutoff() : 0, mat.getDoubleSided(), r2(mat.getMetallicFactor()), r2(mat.getRoughnessFactor()), mat.getEmissiveFactor().map(r2),
    mat.listExtensions().map(e => e.extensionName).sort()]);
};
const looks = new Map();   // look -> shared white material
for (const node of root.listNodes()) {
  const m = node.getMesh(); if (!m || keep.has(node)) continue;
  if (m.listPrimitives().some(p => p.listTargets().length || p.getMode() !== 4)) continue;
  const solid = !startsAny(node.getName(), NO_COLLISION);
  const world = node.getWorldMatrix();
  for (const prim of m.listPrimitives()) {
    const mat = prim.getMaterial();
    const textured = mat && (mat.getBaseColorTexture() || mat.getNormalTexture() || mat.getMetallicRoughnessTexture() || mat.getEmissiveTexture() || mat.getOcclusionTexture());
    const sem = SEM.filter(s => prim.getAttribute(s) && (textured || !s.startsWith('TEXCOORD'))).join(',');
    if (!sem.startsWith('POSITION,NORMAL')) continue;
    const look = lookOf(mat), room = roomOf(node);
    if (!looks.has(look)) looks.set(look, mat ? mat.clone().setName((mat.getName() || 'material').split('/')[0].trim() + ' • shared').setBaseColorFactor([1, 1, 1, 1]) : null);
    const key = `${room}|${look}|${solid}|${sem}`;
    if (!groups.has(key)) groups.set(key, { collection: room, mat: looks.get(look), solid, sem: sem.split(','), parts: [] });
    groups.get(key).parts.push({ prim, world, tint: mat ? mat.getBaseColorFactor() : [1, 1, 1, 1] });
  }
  node.setMesh(null);
}
const buffer = root.listBuffers()[0];
const holder = doc.createNode('Merged scenery');
sceneRoot.addChild(holder);
let merged = 0;
for (const g of groups.values()) {
  let nv = 0, ni = 0;
  for (const part of g.parts) {
    const { prim } = part, n = prim.getAttribute('POSITION').getCount(), src = prim.getIndices();
    const cnt = src ? src.getCount() : n, remap = new Int32Array(n).fill(-1); let used = 0;
    for (let t = 0; t < cnt; t++) { const v = src ? src.getScalar(t) : t; if (remap[v] < 0) remap[v] = used++; }
    part.remap = remap; part.used = used; nv += used; ni += cnt;
  }
  const out = {}; for (const s of g.sem) out[s] = new Float32Array(nv * ({ POSITION: 3, NORMAL: 3, TEXCOORD_0: 2, TEXCOORD_1: 2 }[s]));
  const col = new Uint8Array(nv * 4);
  const idx = new Uint32Array(ni);
  let v0 = 0, i0 = 0;
  for (const { prim, world: w, tint, remap, used } of g.parts) {
    const pos = prim.getAttribute('POSITION'), nor = prim.getAttribute('NORMAL'), n = pos.getCount();
    const vc = prim.getAttribute('COLOR_0'), cc = [1, 1, 1, 1];
    // normal matrix: inverse transpose of the upper 3x3
    const a = w[0], b = w[4], c = w[8], d = w[1], e = w[5], f = w[9], gg = w[2], h = w[6], k = w[10];
    const det = a * (e * k - f * h) - b * (d * k - f * gg) + c * (d * h - e * gg);
    const inv = [(e * k - f * h) / det, (c * h - b * k) / det, (b * f - c * e) / det, (f * gg - d * k) / det, (a * k - c * gg) / det, (c * d - a * f) / det, (d * h - e * gg) / det, (b * gg - a * h) / det, (a * e - b * d) / det];
    const p = [0, 0, 0], q = [0, 0, 0];
    for (let s0 = 0; s0 < n; s0++) {
      const i = remap[s0]; if (i < 0) continue;
      pos.getElement(s0, p);
      out.POSITION.set([w[0] * p[0] + w[4] * p[1] + w[8] * p[2] + w[12], w[1] * p[0] + w[5] * p[1] + w[9] * p[2] + w[13], w[2] * p[0] + w[6] * p[1] + w[10] * p[2] + w[14]], (v0 + i) * 3);
      nor.getElement(s0, q);
      // transpose(inverse) applied to the normal
      let x = inv[0] * q[0] + inv[3] * q[1] + inv[6] * q[2], y = inv[1] * q[0] + inv[4] * q[1] + inv[7] * q[2], z = inv[2] * q[0] + inv[5] * q[1] + inv[8] * q[2];
      const L = Math.hypot(x, y, z) || 1; out.NORMAL.set([x / L, y / L, z / L], (v0 + i) * 3);
      for (const s of g.sem) if (s !== 'POSITION' && s !== 'NORMAL') { const at = prim.getAttribute(s), el = [0, 0]; at.getElement(s0, el); out[s].set([el[0], el[1]], (v0 + i) * 2); }
      if (vc) { vc.getElement(s0, cc); if (cc.length < 4) cc[3] = 1; }
      for (let k = 0; k < 4; k++) col[(v0 + i) * 4 + k] = Math.round(Math.min(1, Math.max(0, tint[k] * (vc ? (cc[k] ?? 1) : 1))) * 255);
    }
    const src = prim.getIndices();
    const cnt = src ? src.getCount() : n;
    for (let t = 0; t < cnt; t += 3) {
      const i1 = src ? src.getScalar(t) : t, i2 = src ? src.getScalar(t + 1) : t + 1, i3 = src ? src.getScalar(t + 2) : t + 2;
      const a1 = v0 + remap[i1], a2 = v0 + remap[i2], a3 = v0 + remap[i3];
      if (det < 0) { idx[i0 + t] = a1; idx[i0 + t + 1] = a3; idx[i0 + t + 2] = a2; }
      else { idx[i0 + t] = a1; idx[i0 + t + 1] = a2; idx[i0 + t + 2] = a3; }
    }
    v0 += used; i0 += cnt;
  }
  const prim = doc.createPrimitive().setMaterial(g.mat).setIndices(doc.createAccessor().setType('SCALAR').setArray(idx).setBuffer(buffer));
  for (const s of g.sem) prim.setAttribute(s, doc.createAccessor().setType({ POSITION: 'VEC3', NORMAL: 'VEC3', TEXCOORD_0: 'VEC2', TEXCOORD_1: 'VEC2' }[s]).setArray(out[s]).setBuffer(buffer));
  prim.setAttribute('COLOR_0', doc.createAccessor().setType('VEC4').setArray(col).setNormalized(true).setBuffer(buffer));
  const matName = g.mat ? g.mat.getName() || 'material' : 'plain';
  const label = `${g.solid ? 'Solid' : 'NoCol'} • ${g.collection.replace(/^\d+\s*\/\s*/, '').trim()} • ${matName}`;
  holder.addChild(doc.createNode(label).setMesh(doc.createMesh(label).addPrimitive(prim)));
  merged++;
}
// tidy: empty nodes with nothing below them go
const removeEmpty = (node) => { for (const c of node.listChildren()) removeEmpty(c); if (!node.getMesh() && !node.listChildren().length && !keep.has(node) && !node.getSkin() && !node.getCamera() && node !== holder && !/^(Spawn|Resident)_/.test(node.getName())) node.dispose(); };
for (const top of sceneRoot.listChildren()) removeEmpty(top);
for (const prim of root.listMeshes().flatMap(m => m.listPrimitives())) if (prim.getAttribute('TANGENT') && !prim.listTargets().length) prim.setAttribute('TANGENT', null);
await doc.transform(dedup(), prune({ keepAttributes: true, keepLeaves: true }));
const after = { tris: tris(), meshes: root.listNodes().filter(n => n.getMesh()).length };
writeFileSync(output, await io.writeBinary(doc));
console.log(JSON.stringify({ before, after, simplifiedAway: Math.round(stat.cut), dropped, mergedMeshes: merged, keptSeparate: [...keep].filter(n => n.getMesh()).length }));
