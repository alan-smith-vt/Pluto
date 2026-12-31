// ================================================================
// overlays.js  --  extra models drawn beside the loaded one (model rail, stage 1).
// Design: vault/viewer/model-rail.md
//
// The loaded model (viewer.js feaModel) is the PRIMARY: it owns the field,
// load cases, legend, groups tab, section cuts and predicates. Overlays are
// other files (e.g. plant steel + pipes over a SAP duct model) drawn as
// reference geometry:
//   - beams only for now (a file with shells draws its beams and says so)
//   - coloured by the overlay's OWN sidecar groups (every element group,
//     envelope order, later wins; no group = neutral grey), or ghosted
//   - placed at true world coordinates: each file's exporter recenter
//     (sidecar units.worldOffset) and the viewer recenter are added back,
//     lengths converted to the primary's unit
//   - pickable: the readout names the overlay, the member label and group
// Each overlay keeps its own sidecar (bound by its own geometryHash); nothing
// is merged.
//
// The rail is an ordered list (2026-12-31): every row has a grip, and the TOP
// row is the active model. Dragging another model above it makes that one the
// active model (promote): it is read again from where it came from and loaded
// as the primary -- its groups in the Groups tab, its supports, loads, checks,
// node numbers and load cases -- and the model that was active becomes an
// overlay in its place. Each model keeps what is its own across the swap: its
// source (so Reload, Auto-reload and Save features follow the active one), its
// features with their unsaved edits, its load case and component. Plan
// rotations are re-based so that nothing moves, and the camera stays on the
// same place.
// Not yet (stage 3): section cuts / predicates across models; shells in an
// overlay (a model with no beams cannot leave the top row).
// ================================================================

var FEAOverlays = (function () {

    var list = [];            // overlay records, in the rail's order (the active model is above them)
    var primaryVisible = true;
    var PRIMARY = {};         // stands for the active model in an order of the rail's rows
    var swapping = false;     // a swap of the active model is under way
    var primaryGhost = false; // whether the active model was translucent as an overlay (it is again when it goes back)
    var dragFrom = -1;        // the row being dragged (0 = the active model), or -1

    // ---- the rail's order (pure; viewer/tests/test_rail.js) ----
    // An item of an order moved from one place to another.
    function moved(order, from, to) {
        var a = order.slice(), x = a.splice(from, 1)[0];
        a.splice(to, 0, x);
        return a;
    }
    // Where a row dropped on row `over` (above it, or below) lands, counted once it has left its old place.
    function dropIndex(from, over, below) {
        var to = over + (below ? 1 : 0);
        return from < to ? to - 1 : to;
    }
    // Plan rotations when the overlay turned r degrees becomes the active model: every other overlay
    // turns by -r, and the model that was active is r degrees the other way (so nothing moves).
    function norm360(a) { return ((a % 360) + 360) % 360; }
    function rebased(rots, r) { return rots.map(function (x) { return norm360(x - r); }); }
    function inverse(r) { return norm360(-r); }

    // An overlay's plan rotation is remembered in the browser, per active model and overlay name (per overlay
    // name alone before 2026-12-31: still read where there is no newer one).
    function rotKey(name) { return 'pluto.ovRot.' + (window.feaPrimaryName || '') + '|' + name; }
    function recallRot(name) {
        try {
            var v = localStorage.getItem(rotKey(name));
            if (v === null) v = localStorage.getItem('pluto.ovRot.' + name);
            return norm360(Number(v) || 0);
        } catch (e0) { return 0; }
    }
    function rememberRot(ov) { try { localStorage.setItem(rotKey(ov.name), String(ov.rotZ)); } catch (e1) {} }
    var GHOST_ALPHA = 0.22;
    var UNIT_M = { m: 1, mm: 0.001, cm: 0.01, in: 0.0254, inch: 0.0254, ft: 0.3048, feet: 0.3048 };

    var elRail = document.getElementById('modelRail');
    var elAdd = document.getElementById('ovAdd');
    var elFile = document.getElementById('ovFile');

    function unitOf(unified) {
        var u = unified && unified.units && unified.units.length;
        return u ? String(u).toLowerCase() : '';
    }
    // The exporter recenter: model.units.worldOffset per the sidecar spec (vault/format/
    // features-sidecar); top-level units.worldOffset accepted too.
    function parseOffset(env) {
        var u = env && ((env.model && env.model.units) || env.units);
        var s = u && u.worldOffset;
        if (!s) return [0, 0, 0];
        var p = String(s).trim().split(/\s+/).map(Number);
        return (p.length === 3 && p.every(isFinite)) ? p : [0, 0, 0];
    }

    // World position of the primary scene origin, in primary file units.
    function primaryOrigin() {
        var o = parseOffset(window.FEAFeatures && FEAFeatures.envelope ? FEAFeatures.envelope() : null);
        var r = (typeof viewRecenter !== 'undefined') ? viewRecenter : null;
        return [(o ? o[0] : 0) + (r ? r[0] : 0), (o ? o[1] : 0) + (r ? r[1] : 0), (o ? o[2] : 0) + (r ? r[2] : 0)];
    }

    // Overlay -> primary length factor (1 with a warning when a unit is unknown).
    function unitScale(ov) {
        var pu = (typeof feaModel !== 'undefined' && feaModel && feaModel.unified) ? unitOf(feaModel.unified) : '';
        var a = UNIT_M[ov.unit], b = UNIT_M[pu];
        ov.unitNote = '';
        if (!a || !b) {
            ov.unitNote = 'units ' + (ov.unit || '?') + ' / ' + (pu || '?') + ': not converted';
            return 1;
        }
        return a / b;
    }

    // Overlay world point (overlay units, its own axes) -> primary world (primary units, primary
    // axes): scale, then rotate rotZ degrees about the vertical (Z) axis through the origin.
    // Used when the two files' plan axes differ (e.g. a SAP model with X = plant north).
    function toPrimaryWorld(ov, w, s) {
        var t = ov.rotZ * Math.PI / 180, c = Math.round(Math.cos(t) * 1e12) / 1e12, sn = Math.round(Math.sin(t) * 1e12) / 1e12;
        var x = w[0] * s, y = w[1] * s;
        return [c * x - sn * y, sn * x + c * y, w[2] * s];
    }

    function placeOne(ov, po) {
        var s = unitScale(ov);
        ov.mesh.scale.setScalar(s);
        ov.mesh.rotation.set(0, 0, ov.rotZ * Math.PI / 180);
        // world(ov) = local + localOrigin + worldOffset; scene = R (world * s) - primary origin
        var w = toPrimaryWorld(ov, [ov.localOrigin[0] + ov.offset[0], ov.localOrigin[1] + ov.offset[1], ov.localOrigin[2] + ov.offset[2]], s);
        ov.mesh.position.set(w[0] - po[0], w[1] - po[1], w[2] - po[2]);
    }

    function reposition() {
        var po = primaryOrigin();
        list.forEach(function (ov) { placeOne(ov, po); });
        render();
        if (typeof needsRender !== 'undefined') needsRender = true;
    }

    // Element groups of the overlay's sidecar -> per-element category + palette.
    function resolveGroups(ov) {
        var n = ov.view.header.nElements;
        var cat = new Float32Array(n); cat.fill(-1);
        ov.groupOfElem = new Int32Array(n); ov.groupOfElem.fill(-1);
        ov.groups = [];
        var items = (ov.envelope && ov.envelope.groups && Array.isArray(ov.envelope.groups.items)) ? ov.envelope.groups.items : [];
        if (!items.length) return { cat: cat, rgb: [[200, 200, 200]] };
        var idx = new Map();
        var ids = ov.view.elemIds;
        for (var e = 0; e < n; e++) idx.set(ids[e], e);
        var beamDomains = {};
        ov.unified.domains.forEach(function (d) { if (d.family === 'beam') beamDomains[d.name] = 1; });
        var rgb = [];
        items.forEach(function (g, gi) {
            rgb.push(g.color ? hexToRgb(g.color) : FEAShaders.categoryColor(gi));
            var count = 0;
            (Array.isArray(g.members) ? g.members : []).forEach(function (m) {
                var d = m.domain || '';
                if (!(d === 'beams' || d === 'beam' || beamDomains[d])) return;
                (m.ids || []).forEach(function (id) {
                    var i = idx.get(id);
                    if (i === undefined) return;
                    cat[i] = gi; ov.groupOfElem[i] = gi; count++;
                });
            });
            ov.groups.push({ name: g.name || ('Group ' + (gi + 1)), count: count });
        });
        return { cat: cat, rgb: rgb };
    }
    function hexToRgb(h) {
        var m = /^#?([0-9a-f]{6})$/i.exec(String(h || ''));
        if (!m) return [200, 200, 200];
        var v = parseInt(m[1], 16);
        return [(v >> 16) & 255, (v >> 8) & 255, v & 255];
    }

    function applyLook(ov) {
        var u = ov.material.uniforms;
        u.uGroupMode.value = ov.hasGroups ? 1 : 0;
        u.uXray.value = ov.ghost ? GHOST_ALPHA : 0;
        ov.material.transparent = ov.ghost;
        ov.material.depthWrite = !ov.ghost;
        ov.mesh.visible = ov.visible;
        if (typeof needsRender !== 'undefined') needsRender = true;
    }

    // binFile: Blob/File of the .bin; jsonFile: its features sidecar (optional).
    // extra: { source, binHandle, featHandle, featName, dirty, lcText, compText, beamText, rotZ, ghost } -- where the
    // model's files came from (FEAFiles' kinds: handles, urls, snapshot) and what it had while it was the
    // active model, so that it can be made the active one (again). Without a source the files given are kept.
    async function add(binFile, jsonFile, name, extra) {
        if (typeof feaModel === 'undefined' || !feaModel) { log('Load a model first; overlays are placed relative to it.'); return null; }
        extra = extra || {};
        var unified = await PlutoFormat.load(binFile, log);
        var view = PlutoFormat.beamView(unified);
        if (!view || view.header.nElements === 0) { log('Overlay ' + name + ': no beams (overlays draw beams only for now).'); return null; }
        var envelope = null;
        if (jsonFile) {
            try { envelope = JSON.parse(await jsonFile.text()); }
            catch (err) { log('Overlay ' + name + ': features file unreadable (' + err.message + ').'); }
        }
        var ov = {
            name: name, unified: unified, view: view, envelope: envelope,
            unit: unitOf(unified), offset: parseOffset(envelope),
            visible: true, ghost: false, hasGroups: false, rotZ: 0,
            source: extra.source || { kind: 'snapshot', bins: [{ file: binFile, name: name }], feat: jsonFile || null },
            binHandle: extra.binHandle || null, featHandle: extra.featHandle || null,
            featName: extra.featName || (jsonFile && jsonFile.name) || '',
            dirty: !!extra.dirty, lcText: extra.lcText || '', compText: extra.compText || '', beamText: extra.beamText || ''
        };
        ov.rotZ = typeof extra.rotZ === 'number' ? norm360(extra.rotZ) : recallRot(name);
        ov.ghost = !!extra.ghost;
        var want = envelope && envelope.model && envelope.model.geometryHash;
        if (want && unified.geometryHash && want !== unified.geometryHash) log('Overlay ' + name + ': ⚠ features geometryHash differs from the file.');

        // Local frame: subtract the bbox centre (whole units) so float32 stays small.
        var xyz = unified.nodes, nn = unified.nNodes;
        var mn = [Infinity, Infinity, Infinity], mx = [-Infinity, -Infinity, -Infinity];
        for (var i = 0; i < nn * 3; i++) { var a = i % 3; if (xyz[i] < mn[a]) mn[a] = xyz[i]; if (xyz[i] > mx[a]) mx[a] = xyz[i]; }
        ov.localOrigin = [Math.round((mn[0] + mx[0]) / 2), Math.round((mn[1] + mx[1]) / 2), Math.round((mn[2] + mx[2]) / 2)];
        for (var j = 0; j < nn * 3; j++) xyz[j] -= ov.localOrigin[j % 3];

        ov.build = FEABeamGeometry.build(view);
        var gr = resolveGroups(ov);
        ov.hasGroups = ov.groups.length > 0;
        FEAAttributes.updateCatIdx(ov.build.geometry, null, ov.build, gr.cat);
        ov.palette = FEAShaders.makePaletteTexture(gr.rgb);
        ov.material = new THREE.ShaderMaterial({
            uniforms: {
                colormap: { value: ov.palette },
                vMin: { value: 0 }, vMax: { value: 1 },
                alarmThreshold: { value: 0 }, alarmColor: { value: new THREE.Vector3(1, 0, 1) },
                uAbs: { value: 0 }, uNeutral: { value: 1 },
                neutralColor: { value: new THREE.Vector3(0.62, 0.64, 0.68) },   // grey: reads as "not the model"
                dispScale: { value: 0 },
                uGroupMode: { value: 0 }, groupPalette: { value: ov.palette }, uGroupCount: { value: Math.max(gr.rgb.length, 1) },
                uXray: { value: 0 }
            },
            vertexShader: FEAShaders.beamVertex,
            fragmentShader: FEAShaders.beamFragment,
            side: THREE.DoubleSide
        });
        ov.mesh = new THREE.Mesh(ov.build.geometry, ov.material);
        ov.mesh.renderOrder = 2;          // after the primary, so a ghost blends over it
        scene.add(ov.mesh);
        list.push(ov);
        applyLook(ov);
        reposition();
        log('Overlay ' + name + ': ' + view.header.nElements + ' beams, ' + ov.groups.length + ' groups, units ' + (ov.unit || '?') +
            (ov.unitNote ? ' (' + ov.unitNote + ')' : '') + '.');
        reportPlacement(ov);                 // last, so it is the line the status shows
        return ov;
    }

    function remove(ov) {
        var i = list.indexOf(ov);
        if (i < 0) return;
        // its features were edited while it was the active model and not saved: they go with it
        if (ov.dirty && typeof confirm === 'function' &&
            !confirm(ov.name + ' has unsaved edits to its features. Remove it and lose them?\n\n(To keep them: drag it to the top of the list and Save features.)')) return;
        scene.remove(ov.mesh);
        ov.build.geometry.dispose(); ov.material.dispose(); ov.palette.dispose();
        list.splice(i, 1);
        render();
        if (typeof needsRender !== 'undefined') needsRender = true;
    }

    // ---- another model made the active one ---------------------------------------------------------
    function selText(id) {
        var el = document.getElementById(id);
        return el && el.selectedIndex >= 0 && el.options[el.selectedIndex] ? el.options[el.selectedIndex].textContent : '';
    }
    // the option of that text chosen, where the select has it (its own change handler does the rest)
    function pickOption(id, text) {
        var el = document.getElementById(id);
        if (!el || !text) return;
        for (var i = 0; i < el.options.length; i++) {
            if (el.options[i].textContent !== text) continue;
            if (el.selectedIndex !== i) { el.selectedIndex = i; el.dispatchEvent(new Event('change')); }
            return;
        }
    }

    // The overlay ov becomes the active model, and the active model an overlay. order: the rail's rows as
    // they are to be afterwards (PRIMARY standing for the model that is active now), ov first; none: ov
    // takes the top and the model that was active the row under it. Both models' files are read before
    // anything changes, so a file that is gone leaves everything as it is. Returns whether it swapped.
    async function promote(ov, order) {
        if (swapping || list.indexOf(ov) < 0) return false;
        if (!window.FEAFiles || !FEAFiles.readSource || typeof loadModels !== 'function') return false;
        swapping = true;
        if (elRail) elRail.classList.add('busy');
        try {
            var bv = window.FEABeams && FEABeams.view ? FEABeams.view() : null;
            if (!bv || !bv.header || bv.header.nElements === 0) {
                log('Models: ' + (window.feaPrimaryName || 'the active model') + ' has no beams, and an overlay draws beams only: it stays the active model.');
                return false;
            }
            // the active model as it is now: its source, its features with their edits, what it shows
            var cur = FEAFiles.currentSource();
            var P = {
                name: window.feaPrimaryName || 'model',
                envelope: (window.FEAFeatures && FEAFeatures.envelope()) ? JSON.parse(FEAFeatures.exportJson()) : null,
                featName: window.FEAFeatures ? String(FEAFeatures.fileName() || '').replace(/ \(unsaved\)$/, '') : '',
                dirty: !!(window.FEAFeatures && FEAFeatures.isDirty()),
                lcText: selText('feaLC'), compText: selText('feaComp'), beamText: selText('beamComp'),
                visible: primaryVisible,
                up: feaModel && feaModel.unified ? (feaModel.unified.upAxis || '') : ''
            };
            var mine, theirs;
            try { mine = await FEAFiles.readSource(ov.source); }
            catch (e1) { log('Models: ' + ov.name + ' cannot be read again (' + e1.message + '), so it stays an overlay. Add it again with "Add overlay…".'); return false; }
            try { theirs = await FEAFiles.readSource(cur.source); }
            catch (e2) { log('Models: ' + P.name + ' cannot be read again to stay as an overlay (' + e2.message + '): nothing changed.'); return false; }

            // its features: the sidecar as it is now (the model's files are read afresh, so a rebuilt model comes
            // with its rebuilt sidecar), unless it has unsaved edits from when it was the active model: those win
            var envNew = ov.envelope, envName = ov.featName;
            if (!ov.dirty && mine.featFile) {
                try { envNew = JSON.parse(await mine.featFile.text()); envName = mine.featFile.name || envName; }
                catch (e4) { log('Models: ' + ov.name + ': its features file is unreadable now (' + e4.message + '); the features it had are kept.'); }
            }

            var r = ov.rotZ, s = unitScale(ov), poOld = primaryOrigin(), before = feaModel, wasGhost = primaryGhost;
            var others = list.filter(function (x) { return x !== ov; });
            // (a model that has not been the active one yet takes the load case and the component of those names
            // from the one that was: two parallel models are compared in the same case)
            var ok = await loadModels(mine.entries, { keepView: true, lcText: ov.lcText || P.lcText || '' });
            if (!ok || feaModel === before) { log('Models: ' + ov.name + ' did not load: nothing changed.'); return false; }
            // its own features, as it had them (edits made while it was the active model before included)
            if (window.FEAFeatures) {
                if (envNew) {
                    FEAFeatures.setEnvelope(envNew, envName || (ov.name + '.features.json'));
                    if (ov.dirty) FEAFeatures.markDirty();
                }
                else if (FEAFeatures.clearEnvelope) FEAFeatures.clearEnvelope();
            }
            FEAFiles.adopt({ source: ov.source, binHandle: ov.binHandle, featHandle: ov.featHandle, primaryName: ov.name });
            pickOption('feaComp', ov.compText || P.compText);
            pickOption('beamComp', ov.beamText || P.beamText);
            setPrimaryVisible(ov.visible);
            primaryGhost = ov.ghost;

            // the overlay it was goes; the model that was active comes back as one, with its features as they were
            scene.remove(ov.mesh);
            ov.build.geometry.dispose(); ov.material.dispose(); ov.palette.dispose();
            list = others.slice();          // (a copy: add() below appends to the list, and `others` must stay the others)
            var pov = null;
            try {
                var pj = P.envelope ? new File([JSON.stringify(P.envelope)], P.featName || (P.name + '.features.json'), { type: 'application/json' }) : null;
                pov = await add(theirs.entries[0].file, pj, P.name, {
                    source: cur.source, binHandle: cur.binHandle, featHandle: cur.featHandle, featName: P.featName, dirty: P.dirty,
                    lcText: P.lcText, compText: P.compText, beamText: P.beamText, rotZ: inverse(r), ghost: wasGhost
                });
            } catch (e3) { log('Models: ' + P.name + ' could not be kept as an overlay (' + e3.message + ').'); }
            if (pov) { pov.visible = P.visible; applyLook(pov); }

            // plan rotations re-based on the new active model, and remembered under its name
            var turned = rebased(others.map(function (x) { return x.rotZ; }), r);
            others.forEach(function (x, i) { x.rotZ = turned[i]; rememberRot(x); });
            if (pov) rememberRot(pov);

            // the rows in the order asked for
            var want = (order || [ov, PRIMARY].concat(others)).slice(1);
            var next = [];
            want.forEach(function (x) { var rec = x === PRIMARY ? pov : x; if (rec && rec !== ov && next.indexOf(rec) < 0 && list.indexOf(rec) >= 0) next.push(rec); });
            list.forEach(function (x) { if (next.indexOf(x) < 0) next.push(x); });
            list = next;

            // the camera stays on the same place: the scene's origin moved from one model's to the other's.
            // Where the two differ in unit, plan axes or up axis, every model is framed anew
            var poNew = primaryOrigin();
            var up = feaModel && feaModel.unified ? (feaModel.unified.upAxis || '') : '';
            reposition();
            if (r === 0 && s === 1 && up === P.up) {
                var d = new THREE.Vector3(poOld[0] - poNew[0], poOld[1] - poNew[1], poOld[2] - poNew[2]);
                camera.position.add(d);
                controls.target.add(d);
                controls.update();
            }
            else fitAll();
            render();
            if (typeof needsRender !== 'undefined') needsRender = true;
            log('Models: ' + ov.name + ' is the active model; ' + P.name + (pov ? ' is an overlay.' : ' could not be kept.'));
            return true;
        } finally {
            swapping = false;
            if (elRail) elRail.classList.remove('busy');
        }
    }

    // A row of the rail moved (0 = the active model): the overlays in their new order, and where the top
    // row changed, the model now there made the active one.
    async function reorder(from, to) {
        var order = [PRIMARY].concat(list);
        if (swapping || from === to || from < 0 || to < 0 || from >= order.length || to >= order.length) return false;
        var next = moved(order, from, to);
        if (next[0] === PRIMARY) { list = next.slice(1); render(); return true; }
        return await promote(next[0], next);
    }

    function setPrimaryVisible(on) {
        primaryVisible = on;
        if (typeof mesh !== 'undefined' && mesh) mesh.visible = on;
        if (typeof feaEdges !== 'undefined' && feaEdges) feaEdges.visible = on;
        var bm = window.FEABeams && FEABeams.mesh();
        if (bm) bm.visible = on && (document.getElementById('beamShow') ? document.getElementById('beamShow').checked : true);
        if (typeof needsRender !== 'undefined') needsRender = true;
    }

    // Nearest visible overlay member under the ray: { overlay, elem, point, distance }.
    function pick(raycaster) {
        var best = null;
        list.forEach(function (ov) {
            if (!ov.visible) return;
            var hits = raycaster.intersectObject(ov.mesh);
            for (var i = 0; i < hits.length; i++) {
                if (hits[i].faceIndex == null) continue;
                if (!best || hits[i].distance < best.distance)
                    best = { overlay: ov, elem: ov.build.triToElem[hits[i].faceIndex], point: hits[i].point, distance: hits[i].distance };
                break;
            }
        });
        return best;
    }

    function fillReadout(hit) {
        var ov = hit.overlay, e = hit.elem, v = ov.view;
        var lbl = v.labels ? v.labels.get(e) : '';
        var g = ov.groupOfElem[e] >= 0 ? ov.groups[ov.groupOfElem[e]].name : 'no group';
        var sec = v.sections && ov.build.sectionOf ? v.sections[ov.build.sectionOf[e]] : null;
        var secB = v.sections && ov.build.sectionOfB ? v.sections[ov.build.sectionOfB[e]] : sec;
        var secName = sec && sec.name ? sec.name + (secB && secB !== sec && secB.name ? ' \u2192 ' + secB.name : '') : '';
        elRoValue.textContent = g;
        elRoValue.className = 'ro-value';
        elRoComp.textContent = 'overlay ' + ov.name + (secName ? ' · ' + secName : '');
        elRoElem.textContent = v.elemIds[e] + (lbl ? ' [' + lbl + ']' : '') + '  (overlay beam)';
        elRoNode.textContent = '—';
        elRoCorners.textContent = '—';
        elRoUV.textContent = '—';
        elRoPos.textContent = roPosText(hit.point) + nativeText(ov, hit.point);
        if (elRoControllingRow) elRoControllingRow.style.display = 'none';
        lastQuery = null;
    }

    // ---- where things are ------------------------------------------------
    // Scene-space box of an object (empty Box3 when nothing to measure).
    function sceneBox(obj) {
        var b = new THREE.Box3();
        if (!obj || !obj.geometry) return b;
        obj.updateMatrixWorld(true);
        b.setFromObject(obj);
        return b;
    }
    function primaryBox() {
        var b = new THREE.Box3();
        if (typeof mesh !== 'undefined' && mesh && feaModel && feaModel.header && feaModel.header.nElements > 0) b.union(sceneBox(mesh));
        var bm = window.FEABeams && FEABeams.mesh();
        if (bm) b.union(sceneBox(bm));
        return b;
    }
    // Box centre in WORLD coordinates (primary units): scene + primary origin.
    function worldCentre(box) {
        if (box.isEmpty()) return null;
        var c = box.getCenter(new THREE.Vector3()), po = primaryOrigin();
        return [c.x + po[0], c.y + po[1], c.z + po[2]];
    }
    function fmtXYZ(v) { return v ? v.map(function (x) { return Math.round(x).toLocaleString('en-US'); }).join(', ') : '—'; }
    function primaryUnit() { return (typeof feaModel !== 'undefined' && feaModel && feaModel.unified) ? (unitOf(feaModel.unified) || '?') : '?'; }

    // Frame the camera on a scene box (also resets near/far to it, so a far-away
    // overlay is not clipped by the main model's far plane).
    function zoomToBox(box) {
        if (box.isEmpty()) return;
        var sph = box.getBoundingSphere(new THREE.Sphere()), rr = sph.radius || 1;
        controls.target.copy(sph.center);
        var dir = camera.position.clone().sub(sph.center);
        if (dir.lengthSq() < 1e-12) dir.set(0.5, 0.45, 0.9);
        camera.position.copy(sph.center).add(dir.normalize().multiplyScalar(rr * 2.6));
        frameCamera(rr);
        controls.update();
        if (typeof needsRender !== 'undefined') needsRender = true;
    }
    function fitAll() {
        var b = new THREE.Box3();
        if (primaryVisible) b.union(primaryBox());
        list.forEach(function (ov) { if (ov.visible) b.union(sceneBox(ov.mesh)); });
        zoomToBox(b);
    }

    // Which plan rotation (0/90/180/270) puts this overlay's centre nearest the main model's.
    function bestRotation(ov) {
        var pb = primaryBox();
        if (pb.isEmpty()) return null;
        var keep = ov.rotZ, po = primaryOrigin(), best = null;
        var pc = pb.getCenter(new THREE.Vector3());
        [0, 90, 180, 270].forEach(function (a) {
            ov.rotZ = a; placeOne(ov, po);
            var oc = sceneBox(ov.mesh).getCenter(new THREE.Vector3());
            var d = oc.distanceTo(pc);
            if (!best || d < best.d) best = { rot: a, d: d };
        });
        ov.rotZ = keep; placeOne(ov, po);
        return best;
    }

    // One log line per overlay: where it is, where the main model is, how far apart.
    function reportPlacement(ov) {
        var pb = primaryBox(), ob = sceneBox(ov.mesh);
        var pc = worldCentre(pb), oc = worldCentre(ob), u = primaryUnit();
        var off = ov.offset.some(function (x) { return x !== 0; }) ? fmtXYZ(ov.offset) + ' ' + (ov.unit || '?')
            : (ov.envelope ? 'none in its features file' : 'none (no features file loaded)');
        var msg = 'Overlay ' + ov.name + ': centre ' + fmtXYZ(oc) + ' ' + u + ' (exporter offset ' + off + '); main model centre ' + fmtXYZ(pc) + ' ' + u;
        if (pc && oc && !pb.isEmpty()) {
            var d = Math.sqrt(Math.pow(oc[0] - pc[0], 2) + Math.pow(oc[1] - pc[1], 2) + Math.pow(oc[2] - pc[2], 2));
            var size = pb.getSize(new THREE.Vector3()).length() || 1;
            msg += '; ' + Math.round(d).toLocaleString('en-US') + ' ' + u + ' apart (' + (d / size).toFixed(1) + ' x the main model size)';
            if (d > 10 * size) {
                var b = bestRotation(ov);
                if (b && b.rot !== ov.rotZ && b.d < 10 * size)
                    msg += ' -- far apart; rotated ' + b.rot + '\u00b0 about Z it lands ' + Math.round(b.d).toLocaleString('en-US') + ' ' + u +
                        ' from it: set "rot" on its row to ' + b.rot;
                else msg += ' -- far apart: check that both files use the same coordinate system and units';
            }
        }
        log(msg + '.');
    }

    // The picked point in the overlay's OWN coordinates (its units and axes), when rotated or scaled.
    function nativeText(ov, p) {
        if (!ov.rotZ && unitScale(ov) === 1) return '';
        var po = primaryOrigin(), s = unitScale(ov);
        var x = p.x + po[0], y = p.y + po[1], z = p.z + po[2];
        var t = -ov.rotZ * Math.PI / 180, c = Math.cos(t), sn = Math.sin(t);
        var nx = (c * x - sn * y) / s, ny = (sn * x + c * y) / s, nz = z / s;
        return '  (' + ov.name + ': ' + nx.toFixed(2) + ', ' + ny.toFixed(2) + ', ' + nz.toFixed(2) + ' ' + (ov.unit || '') + ')';
    }

    // ---- rail ----------------------------------------------------------
    function render() {
        if (!elRail) return;
        elRail.innerHTML = '';
        var hasPrimary = typeof feaModel !== 'undefined' && !!feaModel;
        if (!hasPrimary) { elRail.innerHTML = '<div class="fea-hint">no model loaded</div>'; return; }
        var u = primaryUnit();
        var pBox = primaryBox();
        var grips = list.length > 0;        // (one model alone has nothing to change places with)
        elRail.appendChild(row(window.feaPrimaryName || 'model',
            'active · centre ' + fmtXYZ(worldCentre(pBox)) + ' ' + u, primaryVisible,
            function (on) { setPrimaryVisible(on); }, null, null, true, false, function () { zoomToBox(primaryBox()); }, null, grips ? 0 : -1));
        list.forEach(function (ov, oi) {
            var off = ov.offset.some(function (x) { return x !== 0; }) ? 'offset ' + fmtXYZ(ov.offset) + ' ' + (ov.unit || '?') : 'NO offset';
            var info = ov.view.header.nElements + ' beams · ' + (ov.groups.length ? ov.groups.length + ' groups' : 'no groups') +
                ' · centre ' + fmtXYZ(worldCentre(sceneBox(ov.mesh))) + ' ' + u + ' · ' + off + (ov.unitNote ? ' · ' + ov.unitNote : '');
            elRail.appendChild(row(ov.name + (ov.dirty ? '  *' : ''), info + (ov.dirty ? ' · features with unsaved edits' : ''), ov.visible,
                function (on) { ov.visible = on; applyLook(ov); },
                function (on) { ov.ghost = on; applyLook(ov); }, function () { remove(ov); }, false, ov.ghost,
                function () { zoomToBox(sceneBox(ov.mesh)); },
                { value: ov.rotZ, set: function (a) {
                    ov.rotZ = a;
                    rememberRot(ov);
                    reposition(); reportPlacement(ov);
                } }, oi + 1));
        });
        if (list.length) {
            var fa = document.createElement('button'); fa.className = 'fea-btn'; fa.textContent = 'Fit all models';
            fa.title = 'Frame every visible model (sets the camera range to all of them)';
            fa.addEventListener('click', fitAll);
            var wrap = document.createElement('div'); wrap.className = 'fea-row'; wrap.style.marginTop = '4px';
            wrap.appendChild(fa); elRail.appendChild(wrap);
        }
    }

    // idx: the row's place in the rail (0 = the active model) when the rows can be reordered, else -1
    function row(name, info, visible, onVis, onGhost, onRemove, active, ghost, onZoom, rot, idx) {
        var r = document.createElement('div');
        r.className = 'rail-row' + (active ? ' active' : '');
        if (idx >= 0) {
            // the grip: drag the row by it. The top row is the active model, which shows all its info
            var grip = document.createElement('span');
            grip.className = 'rail-grip'; grip.textContent = '\u2630'; grip.draggable = true;
            grip.title = 'Drag to reorder. The top model is the active one: its groups, supports, loads, checks, node numbers and load cases show';
            grip.addEventListener('dragstart', function (e) {
                dragFrom = idx;
                r.classList.add('dragging');
                try { e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(idx)); e.dataTransfer.setDragImage(r, 12, 12); } catch (err) {}
            });
            grip.addEventListener('dragend', function () { dragFrom = -1; clearDrop(); r.classList.remove('dragging'); });
            // and by the keyboard: the grip focused, the up and down arrows move the row
            grip.tabIndex = 0;
            grip.setAttribute('role', 'button');
            grip.setAttribute('aria-label', 'Reorder ' + name + ' (up and down arrows)');
            grip.addEventListener('keydown', function (e) {
                if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
                e.preventDefault();
                reorder(idx, idx + (e.key === 'ArrowUp' ? -1 : 1)).then(function (done) {
                    if (!done || !elRail) return;
                    var to = idx + (e.key === 'ArrowUp' ? -1 : 1), gs = elRail.querySelectorAll('.rail-grip');
                    if (gs[to]) gs[to].focus();
                });
            });
            r.appendChild(grip);
            r.addEventListener('dragover', function (e) {
                if (dragFrom < 0) return;
                e.preventDefault();
                try { e.dataTransfer.dropEffect = 'move'; } catch (err) {}
                var box = r.getBoundingClientRect(), below = e.clientY > box.top + box.height / 2;
                clearDrop();
                if (dropIndex(dragFrom, idx, below) !== dragFrom) r.classList.add(below ? 'drop-below' : 'drop-above');
            });
            r.addEventListener('dragleave', function () { r.classList.remove('drop-above', 'drop-below'); });
            r.addEventListener('drop', function (e) {
                if (dragFrom < 0) return;
                e.preventDefault();
                var box = r.getBoundingClientRect(), below = e.clientY > box.top + box.height / 2;
                var from = dragFrom, to = dropIndex(dragFrom, idx, below);
                dragFrom = -1; clearDrop();
                reorder(from, to);
            });
        }
        var eye = document.createElement('input');
        eye.type = 'checkbox'; eye.className = 'fea-check'; eye.checked = visible; eye.title = 'Show / hide';
        eye.addEventListener('change', function () { onVis(eye.checked); });
        r.appendChild(eye);
        var txt = document.createElement('div');
        txt.className = 'rail-text';
        var nm = document.createElement('div'); nm.className = 'rail-name'; nm.textContent = name; nm.title = name;
        var sub = document.createElement('div'); sub.className = 'rail-info'; sub.textContent = info; sub.title = info;
        txt.appendChild(nm); txt.appendChild(sub);
        r.appendChild(txt);
        if (onGhost) {
            var gh = document.createElement('label'); gh.className = 'rail-ghost'; gh.title = 'Translucent';
            var gc = document.createElement('input'); gc.type = 'checkbox'; gc.className = 'fea-check'; gc.checked = !!ghost;
            gc.addEventListener('change', function () { onGhost(gc.checked); });
            gh.appendChild(gc); gh.appendChild(document.createTextNode('ghost'));
            r.appendChild(gh);
        }
        if (rot) {
            var sel = document.createElement('select'); sel.className = 'fea-select rail-rot';
            sel.title = 'Rotate this overlay about the vertical (Z) axis, degrees counter-clockwise, when its plan axes differ from the main model\'s';
            [0, 90, 180, 270].forEach(function (a) {
                var o = document.createElement('option'); o.value = String(a); o.textContent = 'rot ' + a + '\u00b0'; sel.appendChild(o);
            });
            sel.value = String(rot.value);
            sel.addEventListener('change', function () { rot.set(Number(sel.value)); });
            r.appendChild(sel);
        }
        if (onZoom) {
            var z = document.createElement('button'); z.className = 'fea-btn rail-x'; z.innerHTML = '&#8982;'; z.title = 'Zoom to this model';
            z.addEventListener('click', onZoom);
            r.appendChild(z);
        }
        if (onRemove) {
            var x = document.createElement('button'); x.className = 'fea-btn rail-x'; x.textContent = '×'; x.title = 'Remove overlay';
            x.addEventListener('click', onRemove);
            r.appendChild(x);
        }
        return r;
    }

    function clearDrop() {
        if (!elRail) return;
        Array.prototype.forEach.call(elRail.querySelectorAll('.drop-above, .drop-below'), function (el) { el.classList.remove('drop-above', 'drop-below'); });
    }

    // ---- file picking: .bin files + their sidecars, paired by base name ----
    function baseName(n) { return String(n).replace(/\.features\.json$/i, '').replace(/\.(bin|json)$/i, ''); }
    // items: [{ file, handle? }] -- picked with the file picker (their handles kept: the overlay can be read
    // again, and saved to, once it is the active model) or through the plain file input (the files as given)
    async function addItems(items) {
        var bins = [], jsons = {};
        Array.prototype.forEach.call(items, function (it) {
            if (/\.json$/i.test(it.file.name)) jsons[baseName(it.file.name)] = it; else bins.push(it);
        });
        for (var i = 0; i < bins.length; i++) {
            var nm = baseName(bins[i].file.name), j = jsons[nm] || null;
            var src = bins[i].handle
                ? { kind: 'handles', bins: [{ handle: bins[i].handle, name: nm }], feat: (j && j.handle) || null }
                : { kind: 'snapshot', bins: [{ file: bins[i].file, name: nm }], feat: j ? j.file : null };
            try { await add(bins[i].file, j ? j.file : null, nm, { source: src, binHandle: bins[i].handle || null, featHandle: (j && j.handle) || null, featName: j ? j.file.name : '' }); }
            catch (err) { log('Overlay ' + bins[i].file.name + ' failed: ' + err.message); }
        }
        render();
    }
    async function addFiles(files) {
        await addItems(Array.prototype.map.call(files, function (f) { return { file: f }; }));
    }
    if (elAdd && elFile) {
        // the same picker as "Choose files" where the browser has it (Chrome / Edge), else the plain file input
        elAdd.addEventListener('click', async function () {
            var items = (window.FEAFiles && FEAFiles.pickFiles) ? await FEAFiles.pickFiles() : null;
            if (items === null) { elFile.value = ''; elFile.click(); return; }
            if (items.length) await addItems(items);
        });
        elFile.addEventListener('change', function () { addFiles(elFile.files); });
    }

    return {
        add: add,
        addFiles: addFiles,
        addItems: addItems,
        remove: remove,
        promote: promote,
        reorder: reorder,
        pick: pick,
        fillReadout: fillReadout,
        reposition: reposition,
        render: render,
        fitAll: fitAll,
        list: function () { return list; },
        // test hooks (viewer/tests/test_rail.js)
        _moved: moved, _dropIndex: dropIndex, _rebased: rebased, _inverse: inverse,
        // a new primary keeps its own visibility; overlays stay and are re-placed
        onPrimaryLoaded: function () { primaryVisible = true; if (!swapping) primaryGhost = false; reposition(); }
    };
})();
