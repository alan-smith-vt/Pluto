---
title: Steel CSV → viewer (usage)
status: current
created: 2026-09-01
---

# Steel CSV → viewer — usage

*↑ [[vault/Pluto Home|Home]] › [[vault/arms/Arms map|Arms map]]*

W-shape members from the production-side SQL dump to a Pluto v4 beam-only file. One
self-contained bridge: `scripts/arms/SteelToPluto.cs` (CSV → members →
`.bin` + `.features.json`). No viewer changes were needed — I sections and
per-member orientation were already in `RawViewerWriter.SectionDef.IShape` and
`beamGeometry.js`.

## Rooms to one viewer model (the usual way in)

`scripts/steel/Build-SteelRooms.ps1` (Windows PowerShell 5.1) takes the steel CSV and writes one viewer model of the rooms asked for, with joints, hinges and open ends: the steel an analysis export would get. No ducts, no SAP, nothing moved or culled.

```powershell
.\Build-SteelRooms.ps1 -Room 'R101'                  # C:\Temp\steel.csv -> C:\Temp\steel-rooms\steel_R101.bin + .features.json
.\Build-SteelRooms.ps1 -Room 'R101', 'R20*'          # several rooms, one model
.\Build-SteelRooms.ps1 -Room 'R101' -Refresh         # run the steel recipe first ([[vault/arms/sql-recipes|sql-recipes]])
```

- **Picked by position (default):** many members have no `Room`, so the tag only says where the room is. The box around a room's tagged members, grown 1 ft (`-PadFt` in plan, `-PadZFt` in height), is the region, and every member in the CSV with at least 2 ft (or half its length) inside it is taken, whatever its own tag. A beam passing through comes in whole. Tagged members are always in. `-TagOnly` = the tagged members alone.
- The report gives each box's size, how many members were added, and which other rooms they are tagged with. `CHECK: one member stretches the box` = a single tagged member far from the rest, probably a wrong tag. The box is square to X / Y, so an L-shaped or turned room takes some of its neighbours.
- The box can only find what is in the CSV: the recipe's `where` decides which shapes are there.
- **Shapes** (from the section name): W; WT as tees, with the CSV's dims; HSS as tubes, sized from the name (`HSS6X4X1/4` = depth x width x wall, `HSS4.000X0.250` = OD x wall, nominal wall); PL as plates (`PL1x26` = thickness x width); L as angles (`L2-1/2x2x1/4` = leg x leg x thickness). Assumed: a plate's width and an angle's first leg lie along the web direction, the heel is at cardinal point 1. A name that does not read, and a double angle (`2L`), is drawn as a placeholder and listed in the report. Only this command takes shapes other than W: the duct model, the combined view and SAP leave them out (`SteelToPluto.AllShapes`).
- **Rooms:** `R101` takes `R101` and shared values such as `R101/R102`, not `R101A`. `R101*` takes every room starting with `R101`, itself included; `*` works only at the end, and each room it finds gets its own box. A member matching two requests is in the model once. Quote the rooms.
- A request that finds nothing stops the run. The report lists the Room values each request found, with counts.
- **Groups:** `Room: <value>` (shared steel has its own row, untagged steel is `Room: (no room)`), `Steel: <section>` coloured shallow to deep, `End: ...` glyphs, `Flag: OPEN_NEAR`. Hover shows section, joints, releases, `MemberOid`, room and CP.
- **Open ends at the edge of the rooms:** steel outside the rooms is not in the model, so a member framing into it shows an open end (pinned or fixed).
- `-Snap contact` (default) or `centreline`: how ends connect, see the steel model section below.
- Code: `scripts/arms/SteelRoomView.cs`; test `scripts/arms/tests/Test-SteelRoomView.ps1`.

## 1. CSV shape

One **row per member** (not per joint, unlike the pipe file). `Export-Csv
-NoTypeInformation`; quoted fields fine. All lengths **meters**, plant frame.

| column | meaning |
|---|---|
| `MemberOid` | unique id; becomes the hover/pick label |
| `X0 Y0 Z0 X1 Y1 Z1` | member end coordinates |
| `SectionName` | e.g. `W12X26`; drives sections + groups |
| `D Bf Tf Tw` | depth, flange width, flange thk, web thk (blank → UNSIZED) |
| `YDirX YDirY YDirZ` | unit vector of section local Y (web, bottom→top flange), world coords; blank → default |
| `Room` | optional; drives the pre-filter |
| `RunName` | optional; diagnostics only |
| `CP` | optional; SP3D cardinal point, 15-point code (8 = top-center, confirmed vs Navisworks 2026-09-02). The routed line passes through the CP, so the section is offset the opposite way (writer `OffsetAy/Az/By/Bz`, viewer applies in the section frame). Blank/0/5/10 = centered; 11–15 (shear-center codes) treated as centroid for doubly-symmetric W (`cp unmapped` counts them). `cpApplied` in the Export summary counts offset members |

Orientation fallback (missing or parallel-to-axis vector, counted in
`orientDefaulted`): web toward global Z projected off the axis; global X for a
near-vertical member.

## 2. Run (production side, PowerShell 5.1, fresh window)

```powershell
. <repo>\scripts\arms\Import-Arms.ps1   # core (scripts/lib) + arms + duct/model, cached dlls
$ex = New-Object SteelToPluto
$ex.Rooms('C:\Temp\steel_v1.csv')                        # optional census
$members = $ex.Build('C:\Temp\steel_v1.csv', '<room>')   # or $ex.Build($csv) for all
$ex.Summary()
$r = [SteelToPluto]::Export($members, 'C:\Temp\steel_<room>', '<plant>/steel/<room>', 'in')
$r.Summary()
```

`PipeCsvReader.cs` stays in the Add-Type set because it defines `PipeBeam`; `Types.cs` supplies `Vec3`.

## 3. What Export does

- Node dedupe by rounded coordinate (`1e-5 m`) — shared work points reconnect the frame; zero-length members dropped before minting nodes.
- One `SectionDef.IShape` per distinct `SectionName` (first row's dims win; disagreeing rows counted in `dimConflicts`). Missing dims → one `UNSIZED` section (generic W8x24-ish) grouped red.
- Recenter at whole-meter bbox center; offset in sidecar `units.worldOffset` (float32 wobble fix, same as pipes).
- Sidecar groups: one per section name, shallow→deep on the blue→red ramp, `UNSIZED` red; tags `["steel","section"]`; `staadName` sanitized.

## 4. View

Drop `.bin` + `.features.json` together on the viewer → **Color by groups** →
**Z up**. Hover shows `MemberOid` and the section name.

## Verified 2026-09-01

Strict C#5 compile (LangVersion 5, warnings-as-errors, dotnet 9 scratch project)
plus end-to-end probe: 6-row CSV → Build/Export (node dedupe, vertical fallback,
missing-YDir default, UNSIZED, zero-length drop, room filter) → binary read back
with the viewer's own `PlutoFormat.load` (sections, params in inches, labels,
groups, worldOffset all correct).

## Combined pipes + steel in one file

> [!note] Full start-to-finish recipe (incl. the pipe bbox fallback):
> [[vault/arms/plant-combined-to-viewer|plant-combined-to-viewer]]. Below is the short form.

`scripts/arms/CombinedToPluto.cs`: one `.bin` + sidecar from both lists —
shared node table (a pipe point and a steel work point within 0.01 mm merge into
one node), one recenter offset, merged section table, groups from both disciplines
(discipline as tags `pipe`/`steel`, not umbrella groups — the viewer resolves one
group per element). Unprefixed `PartOid`/`MemberOid` labels. Unsized groups are
`UNSIZED PIPE` (red) and `UNSIZED STEEL` (orange).

```powershell
. <repo>\scripts\arms\Import-Arms.ps1   # core (scripts/lib) + arms + duct/model, cached dlls (CombinedToPluto included)
$pipes = (New-Object PipeCsvReader).Build('C:\Temp\pipe_v4.csv', '<room>')
$steel = (New-Object SteelToPluto).Build('C:\Temp\steel_v1.csv', '<room>')
$r = [CombinedToPluto]::Export($pipes, $steel, 'C:\Temp\plant_<room>', '<plant>/combined/<room>', 'in')
$r.Summary()
```

Either list may be null/empty (not both). Verified 2026-09-01 same as above
(strict C#5 compile + probe incl. cross-discipline node dedupe + reader readback).

## Steel model: connectivity and boundary conditions (2026-10-30)

`scripts/arms/SteelModel.cs` turns the member list into an analysis model (inches, input frame); shared geometry rules (CP offsets, web / LocalY, node dedupe, ramp) live once in `SteelGeom.cs`, used by SteelToPluto, CombinedToPluto and SteelModel.

- **Snap**: an end within `SnapIn` (6 in) of another centreline connects. Within SnapIn of that member's end -> joins the end; else lands on the centreline and that member is split (continuous). Side landings within 1 in along a member = one joint.
- **Open end** (nothing snapped): slope from horizontal < 45 deg -> PINNED, else FIXED. Within `NearIn` (24 in) of other steel -> flag OPEN_NEAR, a probably missed connection (user 2026-10-30; an earlier far-from-steel flag hit every column foot and told nothing).
- **Hinged** = M2M3 released, torsion kept: ends framing into a continuous member (framed), ends meeting ends (corner), exactly two collinear ends within 5 deg (collinear, own group so the rule can change). 3+ ends at a node with exactly one vertical: the vertical keeps its moments.
- **Stability rules** (user decision 2026-10-30; the demo SAP model could not run MODAL, the zero-stiffness modes were found offline and the fixes checked as patches in SAP 26, first period 0.568 s):
  - **column-base**: the bottom end of a vertical member where every member there rises (a brace landing on the column foot) is FIXED; the column keeps its moments, the braces are M2M3. A hung-frame knee is not a base.
  - **kept moments**: at a joint where every member end would be M2M3 (corner, collinear), one member keeps its moments (vertical, deepest, longest). The statics are unchanged (joint equilibrium makes its end moment zero) and the joint rotation gets stiffness. steel_frames.csv `StabilityI/J = kept`; the viewer still draws a hinge.
  - **PINNED+T**: a lone member pinned at both ends holds the rotation about its own axis at its I joint (steel_joints.csv `TAxisX/Y/Z`).
  - Duct side (duct-supports): pieces with no support get `FLOATING` and stay out of SAP.
- Files: `<out>.steel_joints.csv` (Joint S<n>, X/Y/Z_in, Restraint, Condition, Flags) and `<out>.steel_frames.csv` (Frame SF<n>, JointI/J, coords, Section + dims, Web, CP, OffY/OffZ, ReleaseI/J, EndI/J, MemberOid). Interface post: #hvac laptop:595.
- Hooks for other lanes: `NearestFrame`, `SplitAt` (supports split the steel), `TopAt` (top of steel).
- **Duct pipeline**: `DuctSteel` in duct-config.psd1 (or `-Steel`) makes `Export-DuctsViewer.ps1 -Revit` draw the steel in `<out>_clean.bin` (scripts/duct/model/SteelViewWriter.cs): section groups `Steel: <section>` tagged `context` (grey); end conditions as viewer glyphs (sidecar `look` + `anchors`, one per frame end at t=0/1, legend section "Member ends"): `End: open-pinned` support-pinned and `End: open-fixed` support-fixed (isometric support icons, base out of the member) (tier exception), `End: hinged` half and `End: collinear-hinged` diamond (tier detail); `Flag: OPEN_NEAR` warn glyph on the joint (exception). No marker geometry in the .bin (the 3D collars were retired 2026-10-30). Steel meters are taken as the duct model frame (x 39.37 in), no other transform.
- Tests: `scripts/arms/tests/Test-SteelModel.ps1` (synthetic case per rule).

## Related

- [[vault/arms/pipe-csv-to-viewer|pipe-csv-to-viewer]] — the sibling pipe bridge
- [[vault/format/raw-viewer-writer|raw-viewer-writer]] — binary writer
- [[vault/format/features-sidecar|features-sidecar]] — groups JSON
