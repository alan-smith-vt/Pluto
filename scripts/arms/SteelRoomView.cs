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
public static class SteelRoomView
{
    static readonly CultureInfo Inv = CultureInfo.InvariantCulture;
    static readonly string[] Needed = { "MemberOid", "X0", "Y0", "Z0", "X1", "Y1", "Z1", "SectionName", "D", "Bf", "Tf", "Tw",
        "YDirX", "YDirY", "YDirZ", "Room", "CP" };

    public class Result
    {
        public string BinPath, SidecarPath;
        public List<string> Requests;
        public List<SteelMember> Members;
        public SteelModel Model;
        public int RowsRead, NoRoom, Drawn, Unsized, OrientDefaulted;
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

    public static Result Build(string csvPath, string[] rooms, string outBase, string modelId, SteelModel.Settings settings)
    {
        var r = new Result(); r.Requests = Parse(rooms);
        string header; using (var rd = new StreamReader(csvPath)) header = rd.ReadLine() ?? "";
        var cols = header.Split(',').Select(c => c.Trim().Trim('"')).ToArray();
        string[] missing = Needed.Where(c => !cols.Contains(c)).ToArray();
        if (missing.Length > 0) throw new Exception("steel CSV has no column " + string.Join(", ", missing) + ": " + csvPath);

        var reader = new SteelToPluto(); reader.Progress = false;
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

        r.Lines.Add(string.Format(Inv, "members: {0} in the rooms, {1} drawn as {2} frames, {3} joints", r.Members.Count, r.Drawn, sm.Frames.Count, sm.Joints.Count));
        r.Lines.Add(string.Format(Inv, "ends: {0} connected, {1} open ({2} of them near other steel: Flag: OPEN_NEAR)", sm.Snapped, sm.Open, sm.OpenNear));
        r.Lines.Add(string.Format(Inv, "checks: {0} without dims (UNSIZED STEEL), {1} with a default orientation, {2} not drawn (no length){3}", r.Unsized, r.OrientDefaulted,
            r.NotDrawn.Count, r.NotDrawn.Count > 0 ? ": " + string.Join(" ", r.NotDrawn.Take(5).ToArray()) : ""));
        r.Lines.Add(string.Format(Inv, "whole CSV: {0} members, {1} with no room (never picked)", r.RowsRead, r.NoRoom));
        return r;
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
            string room = m.Room.Trim();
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
