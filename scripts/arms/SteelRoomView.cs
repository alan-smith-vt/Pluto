using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;

// SteelRoomView  --  the steel of one or more rooms, no ducts: steel CSV (SteelToPluto's columns) -> the rooms'
// members -> SteelModel (joints, hinges, open ends) -> one viewer file. C# 5 / Add-Type compatible.
// Runner: scripts\steel\Build-SteelRooms.ps1. Drawing: SteelViewWriter, the same as in the clean duct model, so the
// viewer shows the model an analysis export would get. Members are never moved or culled.
//
// Rooms: a request matches a member when it equals the member's Room or one of its "/" parts (PipeCsvReader.RoomMatch:
// "R1" takes "R1/R2"). A request ending in * takes every room starting with it ("R1*": R1, R1A, R12). Several requests
// make one model; a member that matches more than one is in it once.
//
// Region (default, user 2026-12-30: much of the steel has no Room): the tagged steel only says where a room is. Each
// room gets the box around its tagged members' lines, grown by PadFt / PadZFt, and every member of the CSV with at
// least MinInsideFt (or half its length, if shorter) inside a box is taken, whatever its Room says. Tagged members are
// always in. A wildcard makes one box per room it finds, not one around them all. Options.Region = false = tags only.
public static class SteelRoomView
{
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
    static readonly string[] Needed = { "MemberOid", "X0", "Y0", "Z0", "X1", "Y1", "Z1", "SectionName", "D", "Bf", "Tf", "Tw",
        "YDirX", "YDirY", "YDirZ", "Room", "CP" };

    public class Options
    {
        public bool Region = true;
        public double PadFt = 1, PadZFt = 1;   // plan / height
        public double MinInsideFt = 2;         // more than the pad: a neighbour's beam that only ends on the box stays out
    }

    class Box { public string Room; public int Tagged; public double[] Lo, Hi; public string Note = ""; }   // meters, before the pad

    public class Result
    {
        public string BinPath, SidecarPath;
        public List<string> Requests;
        public List<SteelMember> Members;
        public SteelModel Model;
        public int RowsRead, NoRoom, Tagged, ByPosition, Drawn, Unsized, OrientDefaulted;
        public List<string> NotDrawn = new List<string>();   // zero length, or both ends on one joint
        public List<string> Lines = new List<string>();      // the report
    }

    // "R1, R2*" / { "R1", "R2*" } -> the requests; * only at the end and never alone
    public static List<string> Parse(string[] rooms)
    {
        var l = new List<string>();
        foreach (string s in rooms ?? new string[0])
            foreach (string t in (s ?? "").Split(new[] { ',', ';' }))
            {
                string r = t.Trim();
                if (r.Length == 0) continue;
                int star = r.IndexOf('*');
                if (star == 0) throw new Exception("room '" + r + "': give at least one character before the *");
                if (star > 0 && star != r.Length - 1) throw new Exception("room '" + r + "': * is only allowed at the end");
                if (!l.Contains(r, StringComparer.OrdinalIgnoreCase)) l.Add(r);
            }
        if (l.Count == 0) throw new Exception("no room given");
        return l;
    }

    public static Result Build(string csvPath, string[] rooms, string outBase, string modelId, SteelModel.Settings settings, Options opt)
    {
        opt = opt ?? new Options();
        var r = new Result(); r.Requests = Parse(rooms);
        string header; using (var rd = new StreamReader(csvPath)) header = rd.ReadLine() ?? "";
        var cols = header.Split(',').Select(c => c.Trim().Trim('"')).ToArray();
        string[] missing = Needed.Where(c => !cols.Contains(c)).ToArray();
        if (missing.Length > 0) throw new Exception("steel CSV has no column " + string.Join(", ", missing) + ": " + csvPath);

        var reader = new SteelToPluto(); reader.Progress = false; reader.AllShapes = true;
        List<SteelMember> all = reader.Build(csvPath);
        r.RowsRead = all.Count;
        r.NoRoom = all.Count(m => m.Room.Trim().Length == 0);
        r.Members = all.Where(m => r.Requests.Any(q => PipeCsvReader.RoomMatch(m.Room, q))).ToList();

        // what each request found; a request that finds nothing stops the run, so a typo in a list is not a silent gap
        var none = new List<string>();
        foreach (string q in r.Requests)
        {
            List<SteelMember> hit = r.Members.Where(m => PipeCsvReader.RoomMatch(m.Room, q)).ToList();
            if (hit.Count == 0)
            {
                string[] near = q.EndsWith("*") ? new string[0] : all.Where(m => PipeCsvReader.RoomMatch(m.Room, q + "*"))
                    .Select(m => m.Room.Trim()).Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(x => x, StringComparer.OrdinalIgnoreCase).Take(8).ToArray();
                none.Add("'" + q + "'" + (near.Length > 0 ? " (rooms starting with it: " + string.Join(", ", near) + "; use " + q + "*)" : ""));
                continue;
            }
            r.Lines.Add(string.Format(Inv, "room {0}: {1} members: {2}", q, hit.Count, string.Join(", ",
                hit.GroupBy(m => m.Room.Trim(), StringComparer.OrdinalIgnoreCase).OrderBy(g => g.Key, StringComparer.OrdinalIgnoreCase)
                   .Select(g => g.Key + " (" + g.Count() + ")").ToArray())));
        }
        if (none.Count > 0) throw new Exception("no steel in room " + string.Join("; ", none.ToArray()));

        r.Tagged = r.Members.Count;
        if (opt.Region) TakeRegion(r, all, opt);

        SteelModel sm = SteelModel.Build(r.Members, settings);
        r.Model = sm;
        if (sm.Frames.Count == 0) throw new Exception("every member of these rooms has zero length");
        var drawn = new HashSet<SteelMember>(sm.Frames.Select(f => sm.Members[f.Source]));
        r.Drawn = drawn.Count;
        foreach (SteelMember m in r.Members)
        {
            if (!drawn.Contains(m)) { r.NotDrawn.Add(m.MemberOid); continue; }
            if (!SteelGeom.Sized(m)) r.Unsized++;
            SteelGeom.WebDir(m, ref r.OrientDefaulted);
        }

        Write(r, sm, outBase, modelId);

        r.Lines.Add(string.Format(Inv, "members: {0} picked, {1} drawn as {2} frames, {3} joints", r.Members.Count, r.Drawn, sm.Frames.Count, sm.Joints.Count));
        r.Lines.Add("shapes: " + string.Join(", ", new[] { "W|W", "T|WT", "BOX|HSS", "PIPE|HSS round", "RECT|PL", "L|L", "2L|2L" }.Select(s => s.Split('|'))
            .Where(s => drawn.Any(m => m.Shape == s[0])).Select(s => s[1] + " " + drawn.Count(m => m.Shape == s[0])).ToArray()));
        string[] unread = drawn.Where(m => !SteelGeom.Sized(m)).Select(m => m.SectionName).Distinct(StringComparer.OrdinalIgnoreCase).Take(6).ToArray();
        if (unread.Length > 0) r.Lines.Add("sections without dims (drawn as a placeholder W): " + string.Join(", ", unread));
        r.Lines.Add(string.Format(Inv, "ends: {0} connected, {1} open ({2} of them near other steel: Flag: OPEN_NEAR)", sm.Snapped, sm.Open, sm.OpenNear));
        r.Lines.Add(string.Format(Inv, "checks: {0} without dims (UNSIZED STEEL), {1} with a default orientation, {2} not drawn (no length){3}", r.Unsized, r.OrientDefaulted,
            r.NotDrawn.Count, r.NotDrawn.Count > 0 ? ": " + string.Join(" ", r.NotDrawn.Take(5).ToArray()) : ""));
        r.Lines.Add(string.Format(Inv, "whole CSV: {0} members, {1} with no room ({2} of them picked)", r.RowsRead, r.NoRoom, r.Members.Count(m => m.Room.Trim().Length == 0)));
        return r;
    }

    // the boxes of the requested rooms, and every member inside one added to r.Members (CSV order)
    static void TakeRegion(Result r, List<SteelMember> all, Options opt)
    {
        const double ft = 0.3048;
        var rooms = new SortedSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (string q in r.Requests)
        {
            if (!q.EndsWith("*")) { rooms.Add(q); continue; }
            foreach (SteelMember m in r.Members.Where(x => PipeCsvReader.RoomMatch(x.Room, q)))
            {
                string[] parts = m.Room.Split(new[] { '/', ',', ';' }).Select(x => x.Trim()).Where(x => x.Length > 0 && PipeCsvReader.RoomMatch(x, q)).ToArray();
                if (parts.Length == 0) rooms.Add(m.Room.Trim()); else foreach (string p in parts) rooms.Add(p);
            }
        }
        var boxes = new List<Box>();
        foreach (string room in rooms) boxes.Add(MakeBox(room, r.Members.Where(m => PipeCsvReader.RoomMatch(m.Room, room)).ToList()));
        foreach (Box b in boxes)
        {
            r.Lines.Add(string.Format(Inv, "box {0}: {1:0.#} x {2:0.#} ft in plan, {3:0.#} ft high, from {4} tagged members", b.Room,
                (b.Hi[0] - b.Lo[0]) / ft, (b.Hi[1] - b.Lo[1]) / ft, (b.Hi[2] - b.Lo[2]) / ft, b.Tagged));
            if (b.Note != "") r.Lines.Add(b.Note);
        }

        var pad = new[] { opt.PadFt * ft, opt.PadFt * ft, opt.PadZFt * ft };
        var tagged = new HashSet<SteelMember>(r.Members);
        var picked = new List<SteelMember>(); var added = new List<SteelMember>();
        foreach (SteelMember m in all)
        {
            if (tagged.Contains(m)) { picked.Add(m); continue; }
            double len = Math.Sqrt(Sq(m.P1.X - m.P0.X) + Sq(m.P1.Y - m.P0.Y) + Sq(m.P1.Z - m.P0.Z));
            if (len < 1e-6) continue;
            double need = Math.Min(len / 2, opt.MinInsideFt * ft) - 1e-9;
            if (!boxes.Any(b => InsideShare(m, b, pad) * len >= need)) continue;
            picked.Add(m); added.Add(m);
        }
        r.Members = picked; r.ByPosition = added.Count;
        int blank = added.Count(m => m.Room.Trim().Length == 0);
        r.Lines.Add(string.Format(Inv, "by position: {0} tagged + {1} added ({2} with no room, {3} tagged with another room{4})", r.Tagged, added.Count, blank, added.Count - blank,
            added.Count > blank ? ": " + string.Join(", ", added.Where(m => m.Room.Trim().Length > 0).GroupBy(m => m.Room.Trim(), StringComparer.OrdinalIgnoreCase)
                .OrderByDescending(g => g.Count()).Take(8).Select(g => g.Key + " (" + g.Count() + ")").ToArray()) : ""));
    }

    static double Sq(double x) { return x * x; }

    static Box MakeBox(string room, List<SteelMember> ms)
    {
        var b = new Box { Room = room, Tagged = ms.Count, Lo = new double[3], Hi = new double[3] };
        for (int k = 0; k < 3; k++)
        {
            var lo = ms.OrderBy(m => Math.Min(C(m.P0, k), C(m.P1, k))).ToList();
            var hi = ms.OrderByDescending(m => Math.Max(C(m.P0, k), C(m.P1, k))).ToList();
            b.Lo[k] = Math.Min(C(lo[0].P0, k), C(lo[0].P1, k)); b.Hi[k] = Math.Max(C(hi[0].P0, k), C(hi[0].P1, k));
            if (ms.Count < 3) continue;
            // one member alone far out (a wrong tag?) stretches the box: said, not corrected
            double gLo = Math.Min(C(lo[1].P0, k), C(lo[1].P1, k)) - b.Lo[k], gHi = b.Hi[k] - Math.Max(C(hi[1].P0, k), C(hi[1].P1, k));
            string ax = "XYZ".Substring(k, 1);
            if (gLo > 10 * 0.3048) b.Note += (b.Note != "" ? "\n" : "") + string.Format(Inv, "  CHECK: one member stretches the box {0:0} ft in -{1}: {2}", gLo / 0.3048, ax, lo[0].MemberOid);
            if (gHi > 10 * 0.3048) b.Note += (b.Note != "" ? "\n" : "") + string.Format(Inv, "  CHECK: one member stretches the box {0:0} ft in +{1}: {2}", gHi / 0.3048, ax, hi[0].MemberOid);
        }
        return b;
    }

    static double C(Vec3 p, int k) { return k == 0 ? p.X : k == 1 ? p.Y : p.Z; }

    // the share (0..1) of a member's line inside the padded box
    static double InsideShare(SteelMember m, Box b, double[] pad)
    {
        double t0 = 0, t1 = 1;
        for (int k = 0; k < 3; k++)
        {
            double p = C(m.P0, k), d = C(m.P1, k) - p, lo = b.Lo[k] - pad[k], hi = b.Hi[k] + pad[k];
            if (Math.Abs(d) < 1e-9) { if (p < lo || p > hi) return 0; continue; }
            double a = (lo - p) / d, z = (hi - p) / d;
            t0 = Math.Max(t0, Math.Min(a, z)); t1 = Math.Min(t1, Math.Max(a, z));
        }
        return Math.Max(0, t1 - t0);
    }

    // inches, Z up, recentred on whole feet (the offset is in the sidecar's units.worldOffset)
    static void Write(Result r, SteelModel sm, string outBase, string modelId)
    {
        const string unit = "in"; const double scale = 12;   // file units per foot (SteelViewWriter's convention)
        var lo = new[] { double.MaxValue, double.MaxValue, double.MaxValue }; var hi = new[] { double.MinValue, double.MinValue, double.MinValue };
        foreach (SteelModel.Joint j in sm.Joints)
        {
            var p = new[] { j.X / 12, j.Y / 12, j.Z / 12 };
            for (int k = 0; k < 3; k++) { lo[k] = Math.Min(lo[k], p[k]); hi[k] = Math.Max(hi[k], p[k]); }
        }
        var off = new[] { Math.Round((lo[0] + hi[0]) / 2), Math.Round((lo[1] + hi[1]) / 2), Math.Round((lo[2] + hi[2]) / 2) };

        var nodes = new Dictionary<int, Node>(); int next = 1, nb = 1;
        var sections = new List<RawViewerWriter.SectionDef>();
        var beams = new Dictionary<int, RawViewerWriter.BeamMember>(); var labels = new Dictionary<int, string>();
        SteelViewWriter.View v = SteelViewWriter.Add(sm, nodes, ref next, sections, beams, labels, ref nb, off, scale);

        // beam i + 1 = frame i (SteelViewWriter.Add writes them in order, ids from 1)
        var byRoom = new SortedDictionary<string, List<uint>>(StringComparer.OrdinalIgnoreCase);
        var depth = new Dictionary<string, double>(StringComparer.OrdinalIgnoreCase);
        for (int i = 0; i < sm.Frames.Count; i++)
        {
            SteelMember m = sm.Members[sm.Frames[i].Source];
            string room = m.Room.Trim(); if (room.Length == 0) room = "(no room)";
            labels[i + 1] += " | room " + room + " | CP " + m.Cp;
            List<uint> ids; if (!byRoom.TryGetValue(room, out ids)) { ids = new List<uint>(); byRoom[room] = ids; } ids.Add((uint)(i + 1));
            if (SteelGeom.Sized(m) && !depth.ContainsKey(m.SectionName)) depth[m.SectionName] = m.D;
        }

        var comps = new List<RawViewerWriter.Component>(); comps.Add(new RawViewerWriter.Component("Axial N", "force", "kip"));   // layout only
        var units = new Dictionary<string, string>(); units["length"] = unit;
        r.BinPath = outBase + ".bin"; r.SidecarPath = outBase + ".features.json";
        var w = new RawViewerWriter(r.BinPath, nodes, null, null, null, beams, sections, comps, modelId, units);
        w.SetBeamLabels(labels); w.Write(false);

        var sc = new FeaturesSidecar(); sc.ModelId = modelId; sc.GeometryHash = w.GeometryHash;
        sc.Units["length"] = unit;
        sc.Units["worldOffset"] = string.Format(Inv, "{0} {1} {2}", off[0] * scale, off[1] * scale, off[2] * scale);
        // one group per Room value as it stands in the data, so steel shared by two rooms ("R1/R2") has its own row
        string[] pal = { "#4f8cff", "#ff8a3d", "#3fe0e0", "#b07cff", "#8ae04f", "#ffd23f", "#ff5fa2", "#f0f0f0" }; int pi = 0;
        foreach (KeyValuePair<string, List<uint>> kv in byRoom)
            sc.AddGroup("Room: " + kv.Key, pal[pi++ % pal.Length], "beams", kv.Value, new[] { "steel", "room" }, "ROOM_" + SteelGeom.StaadName(kv.Key));
        SteelViewWriter.AddGroups(sc, v);
        // here the steel is the subject, not the ducts' background: sections coloured shallow -> deep
        List<string> order = depth.OrderBy(x => x.Value).ThenBy(x => x.Key, StringComparer.Ordinal).Select(x => "Steel: " + x.Key).ToList();
        foreach (FeaturesSidecar.Group g in sc.Groups)
        {
            if (!g.Tags.Remove("context")) continue;
            int i = order.FindIndex(x => string.Equals(x, g.Name, StringComparison.OrdinalIgnoreCase));
            if (i >= 0) g.Color = SteelGeom.SizeColor(i, order.Count);
        }
        File.WriteAllText(r.SidecarPath, sc.ToJson(), new UTF8Encoding(false));
    }
}
