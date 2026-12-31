---
title: Model rail — several models in one scene (overlays)
status: current
created: 2026-10-02
---

*↑ [[vault/Pluto Home|Home]] › [[vault/viewer/Viewer map|Viewer map]]*

Several files in one scene, e.g. plant steel and pipes over a SAP duct model. The **Models** list in the Model section is the rail: one row per loaded model, with show/hide.

- **The active model** is the top row. It drives everything model-specific: the Groups tab, Save features, load case / component / legend, supports, loads, checks, node numbers, Find, section cuts and predicates.
- **The other models are overlays:** their beams, coloured by their own groups.
- **Each model keeps its own sidecar**, bound by its own geometryHash. Nothing is merged.
- **Drag a row to the top by its grip (☰) to make that model the active one** (2026-12-31, below). The model that was active becomes an overlay in its place.

## Stage 1: done 2026-10-02 (`viewer/scripts/overlays.js`)

- **Rail:** the loaded model is the active row (show/hide). Overlays are rows with show/hide, **ghost** (translucent) and remove (×). "Add overlay…" takes a `.bin` and its `.features.json` together, paired by base name. URL form: `&ov=<bin url>[,<features url>]`, repeatable.
- **What an overlay draws:**
  - Beams only. A file with shells draws its beams and says so.
  - Colours come from the overlay's own sidecar: every element group, in envelope order, last one wins. Unlike the Groups tab, it ignores `hidden`. Members in no group are grey.
  - Plant steel groups are near-white by the exporter's choice; pipes use the size ramp.
- **Placement:** true world coordinates.
  - For each file: world = local + its exporter recenter (`model.units.worldOffset`) + any viewer recenter.
  - Lengths are converted to the main model's unit (m / mm / cm / in / ft). An unknown unit is flagged on the row and left unconverted.
  - Overlay geometry is built about its own bbox centre and placed by `mesh.position`, so float32 stays small.
- **Where things are (2026-10-02):**
  - Each row shows its world centre; overlays also show their exporter offset, or "NO offset".
  - Per-row zoom-to (which also resets near/far, so a distant overlay is not clipped) and "Fit all models".
  - The status line reports the overlay's and the main model's centres and their distance, and flags "far apart".
- **Plan rotation (2026-10-02):** each overlay has `rot 0/90/180/270` about Z, applied in world coordinates. It is remembered in the browser, per active model and overlay name since 2026-12-31 (per overlay name before: still read where there is no newer value).
  - When the centres are far apart, the status tries all four and names the one that brings them together.
  - **Found on the first real overlay:** the SAP duct model's axes are the plant's turned 90°. SAP (x, y) = plant (y, −x), so the plant overlay needs **rot 270**.
  - With a rotation or unit change, the readout also gives the point in the overlay's own coordinates.
- **Picking:** the nearest visible member across all models wins. The readout names the overlay, member label, section and group, and gives World xyz in true coordinates.
- **Checked** on the synthetic duct shifted to survey coordinates (963000, 662000), with a synthetic plant steel file from `CombinedToPluto` in inches:
  - Placement matches by hand: s0 at survey x 963060 lands at scene −180 under the 963240 recenter.
  - The readout gives true coordinates.
  - Ghost and remove work; there are no console errors.
  - Viewer tests pass.

## Stage 2a: done 2026-12-31. The rows reorder; the top row is the active model

Asked for by the user, for two parallel pipe models: all of one model's info (groups, supports, node numbers, load cases) at a time, and a quick way to change which.

- **The grip (☰)** at the left of every row, once there are two models. Drag a row by it; a line shows where it lands. The grip also takes the keyboard: focused, the up and down arrows move the row.
- **Dropping a model above the top row makes it the active one.** It is read again from where it came from and loaded through the normal path (`loadModels`), so everything the viewer shows of a main model is there. The model that was active is added back as an overlay in the row under it. Moving a row among the overlays only changes the order.
- **Each row keeps where its files came from**, the same three kinds as the main model's source in `files.js`: picked files (handles), addresses (`&ov=`), or the files as given (the plain file input, the demo). The swap hands the source to `FEAFiles` (`adopt`), so **Reload, Auto-reload and Save features follow the active model**.
  - "Add overlay…" uses the same picker as "Choose files…" where the browser has one (Chrome / Edge), so an overlay made active can be reloaded and saved straight to its own sidecar.
  - A model given through the plain file input can be made active, but not reloaded.
- **What goes with a model across the swap:**
  - its features **with unsaved edits**: they are kept in memory while it is an overlay (its row shows `*`), and are there, still unsaved, when it is active again. Removing such an overlay asks first;
  - its load case and components, by name. A model that has not been active yet takes the load case and component of those names from the one that was, so two parallel models are compared in the same case;
  - shown / hidden, and ghost.
- **Nothing moves.**
  - Plan rotations are re-based: the overlay was turned `r`, so the model that was active is turned `360 − r`, and every other overlay by `−r`.
  - The camera stays on the same place: the scene's origin moves from one model's to the other's, and the camera and its target move with it.
  - Where the two models differ in unit, plan axes (`r ≠ 0`) or up axis, every visible model is framed anew instead.
- **Refused, with nothing changed:**
  - a model whose file cannot be read again (both models' files are read before anything is loaded);
  - an active model with no beams, as an overlay draws beams only.
- **Limits:**
  - an active model with shells shows only its beams while it is an overlay; made active again it is whole (the demo's two files and shells come back);
  - overlays do not auto-reload: a model being edited updates on screen only while it is the active one;
  - both models are not fully active at once. Node numbers and support symbols on overlays are not built.
- **Code:** `overlays.js` (`reorder`, `promote`, the grip and the drop line in `row`), `files.js` (`pickFiles`, `readSource`, `currentSource`, `adopt`), `viewer.js` (`loadModels` returns whether it loaded, takes `lcText`, and sets `window.feaPrimaryEntries`), `features.js` (`clearEnvelope`, for a model with no sidecar).
- **Checked:**
  - `viewer/tests/test_rail.js`: where a dragged row lands, the rotations, and the swap's bookkeeping with stand-ins for the viewer's modules.
  - In Chromium on two pipe models, a frame model, two result models and the demo: a real drag to the top and back; each model at the same world centre before and after; a world point at the same pixel; the Groups tab, features file name and node numbers of the new active model; an unsaved colour edit carried there and back; Reload after the swap; three models with rotations 90 and 180, there and back to the start; load case and component kept by name; a missing file; a model with no sidecar; the picker's handles with Save writing the model's own sidecar. No page errors.
  - **Not checked:** a drag in Edge, or on the production machine.

## Stage 2 (task): what is left

Stage 2a switches the active model by loading it again, not by keeping a context per model. Left:

- [ ] Inactive models keep their last look: colours, field, LC. (Per-model contexts for the viewer's global state: `viewer.js` feaModel / feaSet / feaBuild / mesh, LC and legend state; `viewerBeams.js` view / build / material; `features.js` envelope / resolved / palette.)
- [ ] Clicking a member of another model offers to make that model active.
- [ ] Shells in overlays.
- [ ] Node numbers and support symbols on overlays (offered to the user on 2026-12-30; not asked for).

## Stage 3 (task)

- [ ] Section cuts clip every visible model. They are defined on the active model, in world coordinates.
- [ ] Predicates evaluate on the active model.

## Fixed (2026-11-21): `FEAFeatures.worldOffset()` read the wrong path

- It read top-level `units.worldOffset`, but the spec and every exporter (`FeaturesSidecar.cs`) put it under **`model.units`**, so it always returned null. Plant files, recentred by the exporter, showed World xyz and evaluated spatial predicates in the exporter's local frame.
- It now reads `model.units` (a top-level one still accepted), as `overlays.js` always did: the readout shows plant coordinates.
- **Saved predicates keep their meaning.** Their points were in the local frame; the sidecar now writes `predicates.version` 2 (world points), and a version-1 file's points are moved by the offset as it loads ([[vault/format/features-sidecar|features-sidecar]]). `viewer/tests/test_predicates.js` T9 checks it.
