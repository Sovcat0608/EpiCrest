// Verify an authoring handoff directly against the registered PNGs in this checkout.
const fs = require('node:fs');
const path = require('node:path');
const {createHash} = require('node:crypto');
const assert = require('node:assert/strict');
const root = fs.realpathSync(path.join(__dirname, '..'));
const positive = value => Number.isSafeInteger(value) && value > 0;
const object = value => value !== null && typeof value === 'object' && !Array.isArray(value);
const id = value => typeof value === 'string' && /^[A-Za-z][A-Za-z0-9_-]*$/.test(value);
const hash = value => typeof value === 'string' && /^[0-9a-f]{64}$/.test(value);
const pngSignature = Buffer.from('89504e470d0a1a0a', 'hex');

function verify(manifest) {
  assert.equal(manifest.version, 1, 'unsupported handoff version');
  assert.match(manifest.crest, /^[A-Za-z0-9_-]+:[A-Za-z0-9_-]+$/);
  assert.match(manifest.sourceRevision, /^(?:[a-f0-9]{40}|[a-f0-9]{64})$/);
  assert.ok(Array.isArray(manifest.canvas) && manifest.canvas.length === 2 && manifest.canvas.every(positive), 'canvas');
  assert.ok(object(manifest.metadata) && ['producer','source','review'].every(k =>
    typeof manifest.metadata[k] === 'string' && manifest.metadata[k].trim()), 'metadata requires producer, source and review');
  assert.ok(Array.isArray(manifest.layers) && manifest.layers.length, 'layers');
  const ids = new Set(), ranks = new Set(), images = new Map();
  function checkImage(image, w, h) {
    assert.ok(object(image) && hash(image.sha256), 'PNG digest');
    const file = image.path;
    assert.ok(typeof file === 'string' && file.endsWith('.png') && !/[\\:]/.test(file) &&
      file.split('/').every(part => part && part !== '.' && part !== '..'), 'invalid PNG path');
    if (!images.has(file)) {
      const real = fs.realpathSync(path.join(root,file));
      assert.ok(real.startsWith(root + path.sep), 'PNG outside checkout');
      const b = fs.readFileSync(real);
      assert.ok(b.length >= 33 && b.subarray(0,8).equals(pngSignature) && b.readUInt32BE(8) === 13 &&
        b.toString('ascii',12,16) === 'IHDR' && b[24] === 8 && b[25] === 6, 'expected RGBA8 PNG: '+file);
      images.set(file,[b.readUInt32BE(16),b.readUInt32BE(20),createHash('sha256').update(b).digest('hex')]);
    }
    assert.deepEqual(images.get(file),[w,h,image.sha256], 'registration or digest mismatch: '+file);
  }
  for (const layer of manifest.layers) {
    assert.ok(id(layer.id) && !ids.has(layer.id), 'invalid or repeated layer ID');
    assert.ok(Number.isSafeInteger(layer.z) && !ranks.has(layer.z), 'invalid or repeated z');
    ids.add(layer.id); ranks.add(layer.z);
    assert.ok(Array.isArray(layer.rect) && layer.rect.length === 4 && layer.rect.every(Number.isSafeInteger), 'rect');
    const [, , w, h] = layer.rect;
    assert.ok(positive(w) && positive(h), 'crop dimensions');
    assert.ok(Array.isArray(layer.pivot) && layer.pivot.length === 2 && layer.pivot.every(Number.isFinite), 'pivot');
    assert.ok(Array.isArray(layer.receivers) && layer.receivers.every(r=>id(r) && r!==layer.id)
      && new Set(layer.receivers).size===layer.receivers.length, 'receiver IDs');
    checkImage(layer.rest,w,h);
    assert.ok(object(layer.tracks),'tracks');
    for (const [name,track] of Object.entries(layer.tracks)) {
      assert.ok(['idle','channelStart','channelHold','channelEnd','impact'].includes(name), 'unknown track '+name);
      assert.equal(track.loop, name==='idle' || name==='channelHold', 'loop flag for '+name);
      assert.ok(positive(track.ticksPerSecond) && Array.isArray(track.frames) && track.frames.length, 'empty track or invalid timebase');
      for (const frame of track.frames) {
        assert.ok(positive(frame.ticks),'invalid frame duration');
        checkImage(frame,w,h);
      }
    }
  }
  return {layers:ids.size,images:images.size};
}

if (require.main === module) {
  try {
    assert.ok(process.argv[2], 'Usage: node tools/check-asset-handoff.cjs <manifest.json>');
    console.log('Verified handoff',verify(JSON.parse(fs.readFileSync(process.argv[2],'utf8'))));
  } catch (e) {
    console.error(e.message);
    process.exitCode=1;
  }
}
module.exports = {verify};
