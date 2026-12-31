// Headless test for the model rail's reordering (overlays.js): where a dragged row lands, the plan rotations
// re-based when another model becomes the active one, and the swap itself -- the dragged model loaded as the
// primary from its own source, the model that was active kept as an overlay with its source, its features
// (unsaved edits included), its load case and its ghost, the camera kept on the same place, and nothing
// changed when a file cannot be read. The viewer's modules are stand-ins; the swap's bookkeeping is real.
//   node viewer/tests/test_rail.js
const fs = require('fs'), path = require('path'), vm = require('vm');
global.window = global;
const logs = [];
global.log = (m) => logs.push(String(m));
global.localStorage = (() => { const m = new Map(); return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)) }; })();
if (typeof File === 'undefined') global.File = class extends Blob { constructor(parts, name) { super(parts); this.name = name; } };

// ---- the page: two selects whose chosen text the swap reads
const selects = {
    feaLC: { options: [{ textContent: 'LC1' }, { textContent: 'LC2' }], selectedIndex: 0, dispatchEvent() {} },
    beamComp: { options: [{ textContent: 'DX' }, { textContent: 'DY' }], selectedIndex: 0, dispatchEvent() {} }
};
global.document = { getElementById: (id) => selects[id] || null };

// ---- three.js, the scene and the camera: only what placing an overlay touches
class V3 {
    constructor(x, y, z) { this.x = x || 0; this.y = y || 0; this.z = z || 0; }
    set(x, y, z) { this.x = x; this.y = y; this.z = z; return this; }
    add(v) { this.x += v.x; this.y += v.y; this.z += v.z; return this; }
}
class Box3 { union() { return this; } isEmpty() { return true; } setFromObject() { return this; } getCenter(v) { return v; } getSize(v) { return v; } }
global.THREE = {
    Vector3: V3, Box3: Box3, DoubleSide: 2,
    ShaderMaterial: class { constructor(o) { this.uniforms = o.uniforms; } dispose() { this.gone = true; } },
    Mesh: class {
        constructor(g, m) { this.geometry = g; this.material = m; this.position = new V3(); this.visible = true; this.rot = 0;
            const me = this; this.scale = { setScalar() {} }; this.rotation = { set(x, y, z) { me.rot = z; } }; }
        updateMatrixWorld() {}
    }
};
const inScene = new Set();
global.scene = { add: (m) => inScene.add(m), remove: (m) => inScene.delete(m) };
global.camera = { position: new V3(10, 20, 30) };
global.controls = { target: new V3(1, 2, 3), update() {} };
global.frameCamera = () => {};
global.needsRender = false;

// ---- model files: a "file" is { model: { unit, recenter, nBeams, bad } }
global.PlutoFormat = {
    load: async (file) => ({ nodes: new Float64Array(6), nNodes: 2, units: { length: file.model.unit || 'in' }, geometryHash: '', domains: [{ family: 'beam', name: 'beams' }], _m: file.model }),
    beamView: (u) => ({ header: { nElements: u._m.nBeams === undefined ? 4 : u._m.nBeams }, elemIds: [1, 2, 3, 4] })
};
global.FEABeamGeometry = { build: () => ({ geometry: { dispose() {} } }) };
global.FEAAttributes = { updateCatIdx() {} };
global.FEAShaders = { makePaletteTexture: () => ({ dispose() {} }), categoryColor: () => [1, 2, 3], beamVertex: '', beamFragment: '' };
let primaryBeams = 4;
global.FEABeams = { view: () => ({ header: { nElements: primaryBeams } }), mesh: () => null };

// ---- the viewer's load of the main model
global.feaModel = null; global.viewRecenter = null;
const loads = [];
global.loadModels = async (entries, opts) => {
    loads.push({ names: entries.map((e) => e.name), opts: opts || {} });
    const m = entries[0].file.model;
    if (m.bad) return false;
    global.feaModel = { unified: { units: { length: m.unit || 'in' }, upAxis: m.up || 'Z' }, header: { nElements: 0 } };
    global.viewRecenter = m.recenter || null;
    window.feaPrimaryName = entries.map((e) => e.name).join(' + ');
    window.feaPrimaryEntries = entries;
    FEAOverlays.onPrimaryLoaded();
    return true;
};

// ---- the features module and the files module: what the active model has
const feat = { env: null, name: '', dirty: false };
global.FEAFeatures = {
    envelope: () => feat.env, exportJson: () => (feat.env ? JSON.stringify(feat.env) : null), fileName: () => feat.name, isDirty: () => feat.dirty,
    setEnvelope: (o, n) => { feat.env = o; feat.name = n; feat.dirty = false; },
    clearEnvelope: () => { feat.env = null; feat.name = ''; feat.dirty = false; },
    markDirty: () => { feat.dirty = true; }
};
let cur = null;      // the active model's source record
global.FEAFiles = {
    readSource: async (src) => { if (src.gone) throw new Error('404'); return { entries: src.bins.map((b) => ({ file: b.file, name: b.name })), featFile: src.feat || null }; },
    currentSource: () => cur,
    adopt: (rec) => { cur = rec; }
};

vm.runInThisContext(fs.readFileSync(path.join(__dirname, '..', 'scripts', 'overlays.js'), 'utf8'), { filename: 'overlays.js' });

let fails = 0;
const assert = (c, m) => { if (!c) { fails++; console.error('FAIL ' + m); } else console.log('ok   ' + m); };
const env = (off) => ({ format: 'pluto-features', version: 1, model: { units: { worldOffset: off } }, groups: { version: 1, items: [{ name: 'G1', color: '#112233', members: [] }] } });
const src = (name, model) => ({ kind: 'snapshot', bins: [{ file: { model: model }, name: name }], feat: null });
const names = () => [window.feaPrimaryName].concat(FEAOverlays.list().map((o) => o.name)).join(',');
const rots = () => FEAOverlays.list().map((o) => o.rotZ).join(',');
const sidecar = (obj, name) => new File([JSON.stringify(obj)], name);

(async () => {
    // ---- where a dragged row lands, and the rotations when the active model changes
    assert(FEAOverlays._moved(['a', 'b', 'c'], 2, 0).join() === 'c,a,b' && FEAOverlays._moved(['a', 'b', 'c'], 0, 2).join() === 'b,c,a', 'a row moved up and down an order');
    assert(FEAOverlays._dropIndex(1, 0, false) === 0, 'the second row dropped on the upper half of the first: it is the first');
    assert(FEAOverlays._dropIndex(0, 1, false) === 0 && FEAOverlays._dropIndex(1, 0, true) === 1, 'dropped beside its own place: it stays');
    assert(FEAOverlays._dropIndex(0, 1, true) === 1 && FEAOverlays._dropIndex(0, 2, true) === 2 && FEAOverlays._dropIndex(2, 0, true) === 1, 'dropped on the lower half of a row: it lands under that row');
    assert(FEAOverlays._rebased([180, 0, 90], 90).join() === '90,270,0' && FEAOverlays._inverse(90) === 270 && FEAOverlays._inverse(0) === 0, 'rotations re-based on an overlay turned 90: the others by -90, the old active model 270');

    // ---- three models: A active; B (turned 90) and C (turned 180) as overlays
    const A = { unit: 'in', recenter: null }, B = { unit: 'in', recenter: [1000, 0, 0] }, C = { unit: 'in' };
    cur = { source: src('A', A), binHandle: 'hA', featHandle: 'fA', primaryName: 'A' };
    await loadModels([{ file: { model: A }, name: 'A' }]);
    FEAFeatures.setEnvelope(env('100 0 0'), 'A.features.json');
    const envB = env('40 0 0');
    const b = await FEAOverlays.add({ model: B }, sidecar(envB, 'B.features.json'), 'B', { source: src('B', B), featHandle: 'fB', rotZ: 90, ghost: true });
    const c = await FEAOverlays.add({ model: C }, null, 'C', { source: src('C', C), rotZ: 180 });
    assert(names() === 'A,B,C' && rots() === '90,180' && inScene.size === 2, 'A active, B and C overlays');
    loads.length = 0;

    assert(await FEAOverlays.reorder(2, 1) && names() === 'A,C,B' && loads.length === 0, 'an overlay moved among the overlays: the order changes, nothing is loaded');
    await FEAOverlays.reorder(1, 2);
    assert(!(await FEAOverlays.reorder(1, 1)) && !(await FEAOverlays.reorder(1, 5)), 'a move to its own place or off the list: nothing');

    // A has an unsaved edit and shows LC2 / DY; B is made the active model
    feat.env.groups.items[0].color = '#ff00ff'; feat.dirty = true;
    selects.feaLC.selectedIndex = 1; selects.beamComp.selectedIndex = 1;
    assert(await FEAOverlays.reorder(1, 0), 'the first overlay dragged to the top');
    assert(loads.length === 1 && loads[0].names.join() === 'B' && loads[0].opts.keepView === true, 'it is loaded as the main model from its own source, the camera kept');
    assert(loads[0].opts.lcText === 'LC2', 'a model not active before is asked for the load case that was showing');
    assert(names() === 'B,A,C', 'order: the dragged model, the one that was active, the rest');
    assert(rots() === '270,90', 'rotations re-based: the model that was active 270, the other 180 - 90 = 90');
    assert(feat.env && feat.env.model.units.worldOffset === '40 0 0' && feat.name === 'B.features.json' && !feat.dirty, 'its own features are the active ones');
    assert(cur.source.bins[0].name === 'B' && cur.featHandle === 'fB' && cur.primaryName === 'B', 'Reload and Save follow its files');
    const a = FEAOverlays.list()[0];
    assert(a.name === 'A' && a.source.bins[0].name === 'A' && a.featHandle === 'fA' && a.binHandle === 'hA', 'the model that was active keeps its source as an overlay');
    assert(a.dirty && a.envelope.groups.items[0].color === '#ff00ff' && a.featName === 'A.features.json', 'and its features with the unsaved edit');
    assert(a.lcText === 'LC2' && a.beamText === 'DY' && a.ghost === false, 'and what it was showing');
    assert(!inScene.has(b.mesh) && b.material.gone && inScene.size === 2, 'the overlay that became the main model is gone from the scene');
    assert(localStorage.getItem('pluto.ovRot.B|A') === '270' && localStorage.getItem('pluto.ovRot.B|C') === '90', 'the rotations are remembered under the new active model');

    // back: A is asked for its own load case, has its edit back and unsaved; B is a ghost again; rotations as at the start
    selects.feaLC.selectedIndex = 0;
    loads.length = 0;
    assert(await FEAOverlays.reorder(1, 0) && names() === 'A,B,C' && rots() === '90,180', 'dragged back: the order and the rotations of the start');
    assert(loads[0].opts.lcText === 'LC2', 'the model is asked for the load case it had');
    assert(feat.dirty && feat.env.groups.items[0].color === '#ff00ff' && feat.name === 'A.features.json', 'its edit is there, still unsaved');
    assert(FEAOverlays.list()[0].ghost === true && FEAOverlays.list()[0].lcText === 'LC1', 'the other is a ghost again, and keeps the case it showed');
    feat.dirty = false;

    // ---- nothing changes when a file cannot be read, or the model does not load
    const before = names() + '|' + rots();
    FEAOverlays.list()[1].source.gone = true;
    loads.length = 0;
    assert(!(await FEAOverlays.reorder(2, 0)) && loads.length === 0 && names() + '|' + rots() === before && cur.primaryName === 'A', 'an overlay whose file is gone: it stays an overlay, nothing is loaded');
    FEAOverlays.list()[1].source.gone = false;
    cur.source.gone = true;
    assert(!(await FEAOverlays.reorder(2, 0)) && loads.length === 0 && names() + '|' + rots() === before, 'the active model\'s file is gone: nothing changes (it could not stay as an overlay)');
    cur.source.gone = false;
    C.bad = true;
    assert(!(await FEAOverlays.reorder(2, 0)) && names() + '|' + rots() === before && cur.primaryName === 'A' && feat.name === 'A.features.json', 'the model does not load: nothing changes');
    C.bad = false;
    primaryBeams = 0;
    loads.length = 0;
    assert(!(await FEAOverlays.reorder(1, 0)) && loads.length === 0 && logs.some((m) => /no beams/.test(m)), 'an active model with no beams stays on top (an overlay draws beams only), and says so');
    primaryBeams = 4;

    // ---- a model with no sidecar made active: no features stay on it
    assert(await FEAOverlays.reorder(2, 0) && names() === 'C,A,B' && feat.env === null, 'a model with no sidecar made active: the features are cleared');
    assert(rots() === '180,270', 'rotations: the old active model 360 - 180, the other 90 - 180');
    await FEAOverlays.reorder(1, 0);
    assert(names() === 'A,C,B' && rots() === '180,90' && feat.name === 'A.features.json', 'and back');

    // ---- the camera stays on the same place where the models share plan axes and unit
    await FEAOverlays.reorder(2, 1);                                  // A, B, C
    FEAOverlays.list()[0].rotZ = 0; FEAOverlays.list()[1].rotZ = 0;
    camera.position.set(10, 20, 30); controls.target.set(1, 2, 3);
    // A's scene origin is at world 100 (its sidecar offset); B's at 40 + 1000 (offset + recentring)
    await FEAOverlays.reorder(1, 0);
    assert(window.feaPrimaryName === 'B' && camera.position.x === 10 + 100 - 1040 && controls.target.x === 1 + 100 - 1040 && camera.position.y === 20,
        'no rotation, one unit: the camera and its target move by the change of the scene\'s origin');

    // ---- the sidecar is read afresh with the model, unless the model has unsaved edits of its own
    const back = FEAOverlays.list()[0];                               // A, an overlay now, with the features it had
    back.source.feat = sidecar(env('7 0 0'), 'A.features.json');      // its sidecar was written again since
    await FEAOverlays.reorder(1, 0);
    assert(window.feaPrimaryName === 'A' && feat.env.model.units.worldOffset === '7 0 0' && !feat.dirty, 'made active, a model comes with its sidecar as it is now');
    feat.env.groups.items[0].color = '#00ff00'; feat.dirty = true;
    await FEAOverlays.reorder(1, 0);                                  // B active; A an overlay with an unsaved edit
    FEAOverlays.list()[0].source.feat = sidecar(env('9 0 0'), 'A.features.json');
    await FEAOverlays.reorder(1, 0);
    assert(feat.env.model.units.worldOffset === '7 0 0' && feat.env.groups.items[0].color === '#00ff00' && feat.dirty, 'but its unsaved edits win over a sidecar written since');
    feat.dirty = false;

    // ---- removing an overlay whose features have unsaved edits asks first
    const ov = FEAOverlays.list()[0];
    ov.dirty = true;
    const n0 = FEAOverlays.list().length;
    global.confirm = () => false;
    FEAOverlays.remove(ov);
    assert(FEAOverlays.list().length === n0, 'an overlay with unsaved feature edits: removing it asks (declined: it stays)');
    global.confirm = () => true;
    FEAOverlays.remove(ov);
    assert(FEAOverlays.list().length === n0 - 1 && !inScene.has(ov.mesh), 'accepted: it is removed');

    console.log(fails ? fails + ' FAILED' : 'all passed');
    process.exit(fails ? 1 : 0);
})();
