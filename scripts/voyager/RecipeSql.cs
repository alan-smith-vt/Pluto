// RecipeSql.cs - builds one read-only SELECT from a recipe (JSON) over the SP3D Core tables.
//
// C# 5, compiled with SqlExplorer.cs and Atlas.cs in one Add-Type call (Import-SqlExplorer.ps1).
// The recipe, the relation GUIDs (relations.json) and the interface ids (iids.json) live only on the
// production box (gitignored). This file knows the generic Core layout and nothing about any object type:
//   CoreBaseClass (oid, classid, persistentFlag)
//   CoreRelationOrigin (oid -> oidTarget, relationType, relationName)
//   CoreDoubleAttribute / CoreBstrAttribute (oid, iid, dispid, value)
// Usage and the recipe format: vault/arms/sql-recipes.md.
//
// Recipe shape (all names are aliases or identifiers; no literal SQL is accepted):
// {
//   "anchor":  { "class": 123 | "role:<name>", "db": "MDB", "liveMask": 1024, "idColumn": "Oid" },
//   "nodes":   [ { "name": "n1", "from": "anchor", "rel": "G_X", "dir": "out" | "in", "otherClass": 12,
//                  "required": false, "db": "MDB" },
//                { "name": "n2", "kind": "byName", "from": "n1", "db": "CDB", "table": "T",
//                  "nameColumn": "C1", "oidColumn": "C2", "collate": false, "required": false } ],
//   "columns": [ { "name": "A", "node": "n1", "field": "oid" | "relationName" },
//                { "name": "B", "node": "n1", "table": "T", "column": "c", "key": "oid", "db": "MDB" },
//                { "name": "C", "node": "n2", "eav": "double" | "bstr", "iid": "IID_X", "dispid": 1, "db": "CDB" } ],
//   "where":   [ { "column": "A", "like": "pattern" } | { "column": "A", "notNull": true } ]
// }
// "dir": "out" follows edges node -> target (the new node is oidTarget); "in" follows edges into the node
// (the new node is the edge's oid). "otherClass" keeps only edges whose new node has that classid; it is
// applied inside the hop, so a class filter never fans a LEFT JOIN out. Hops are LEFT JOINs unless "required".

using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Voyager
{
    public class RecipeQuery
    {
        public string Sql;                       // the full SELECT
        public List<string> Columns = new List<string>();
        public string IdColumn;
        public string CountSql;                  // rows, distinct ids, non-null count per column
        // -Trace: one count query per step (start class, each node, all columns, each filter), cumulative.
        // Each returns rows, ids (distinct start oids) and reached (rows where that step's node / value is not null).
        public List<string> TraceLabels = new List<string>();
        public List<string> TraceSql = new List<string>();
    }

    public static class RecipeSql
    {
        static readonly Regex Ident = new Regex("^[A-Za-z_][A-Za-z0-9_]*$");
        static readonly Regex GuidRx = new Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");

        // relations: alias -> GUID; iids: alias -> interface id (a GUID or a number, as stored)
        public static RecipeQuery Build(string recipeJson, IDictionary<string, string> relations, IDictionary<string, string> iids, string plant, int top)
        {
            if (String.IsNullOrEmpty(plant) || plant == "<plant>") { throw new Exception("plant not set (config.json \"plant\")"); }
            CheckIdent(plant, "plant");
            var ser = new JavaScriptSerializer();
            var r = ser.Deserialize<Dictionary<string, object>>(recipeJson);
            var anchor = Obj(r, "anchor", true);

            var nodeOid = new Dictionary<string, string>(StringComparer.Ordinal);   // node name -> SQL expression of its oid
            var nodeRel = new Dictionary<string, string>(StringComparer.Ordinal);   // node name -> SQL expression of the edge's relationName
            var joins = new StringBuilder();
            string adb = Str(anchor, "db", "MDB");
            string anchorClass = ClassId(Val(anchor, "class", true));
            int liveMask = Int(anchor, "liveMask", 0);
            string idColumn = Str(anchor, "idColumn", "Oid"); CheckIdent(idColumn, "anchor.idColumn");
            nodeOid["anchor"] = "a.oid";
            // trace steps for the nodes: label, length of the join text up to and including that node, node oid
            var stepLabel = new List<string>(); var stepLen = new List<int>(); var stepExpr = new List<string>();

            int h = 0;
            foreach (object o in List(r, "nodes"))
            {
                var n = (Dictionary<string, object>)o;
                string name = Str(n, "name", null); CheckIdent(name, "node name");
                if (nodeOid.ContainsKey(name)) { throw new Exception("node '" + name + "' defined twice"); }
                string from = Str(n, "from", "anchor");
                if (!nodeOid.ContainsKey(from)) { throw new Exception("node '" + name + "': from '" + from + "' is not defined above it"); }
                string join = Bool(n, "required", false) ? "JOIN" : "LEFT JOIN";
                string db = Str(n, "db", adb);
                string al = "h" + (h++);
                if (Str(n, "kind", "hop") == "byName")
                {
                    if (!nodeRel.ContainsKey(from)) { throw new Exception("node '" + name + "': byName needs a relation hop as 'from'"); }
                    string table = Str(n, "table", null), nameCol = Str(n, "nameColumn", null), oidCol = Str(n, "oidColumn", null);
                    CheckIdent(table, "table"); CheckIdent(nameCol, "nameColumn"); CheckIdent(oidCol, "oidColumn");
                    string coll = Bool(n, "collate", false) ? " COLLATE DATABASE_DEFAULT" : "";
                    joins.AppendFormat("{0} {1}{2} {3} ON {3}.{4}{5} = {6}{5}\r\n", join, P(plant, db), table, al, nameCol, coll, nodeRel[from]);
                    nodeOid[name] = al + "." + oidCol;
                    stepLabel.Add(String.Format("node {0} (byName {1}.{2}){3}", name, table, nameCol, join == "JOIN" ? ", required" : ""));
                    stepLen.Add(joins.Length); stepExpr.Add(nodeOid[name]);
                    continue;
                }
                string dir = Str(n, "dir", "out");
                if (dir != "out" && dir != "in") { throw new Exception("node '" + name + "': dir must be out or in"); }
                string near = dir == "out" ? "oid" : "oidTarget", far = dir == "out" ? "oidTarget" : "oid";
                var conds = new List<string>();
                string rel = Str(n, "rel", null);
                if (rel != null) { conds.Add("r.relationType = '" + Guid(Lookup(relations, rel, "relations.json")) + "'"); }
                string cls = "";
                object oc; if (n.TryGetValue("otherClass", out oc) && oc != null)
                {
                    cls = String.Format(" JOIN {0}CoreBaseClass c ON c.oid = r.{1} AND c.classid = {2}", P(plant, db), far, ClassId(oc));
                }
                if (rel == null && cls == "") { throw new Exception("node '" + name + "': give rel, otherClass or both"); }
                joins.AppendFormat("{0} (SELECT r.{1} AS nearOid, r.{2} AS farOid, r.relationName FROM {3}CoreRelationOrigin r{4}{5}) {6}\r\n    ON {6}.nearOid = {7}\r\n",
                    join, near, far, P(plant, db), cls, conds.Count > 0 ? " WHERE " + String.Join(" AND ", conds.ToArray()) : "", al, nodeOid[from]);
                nodeOid[name] = al + ".farOid";
                nodeRel[name] = al + ".relationName";
                stepLabel.Add(String.Format("node {0} ({1} from {2}{3}{4}){5}", name, dir, from, rel != null ? ", " + rel : "",
                    oc != null ? ", class " + Convert.ToString(oc, CultureInfo.InvariantCulture) : "", join == "JOIN" ? ", required" : ""));
                stepLen.Add(joins.Length); stepExpr.Add(nodeOid[name]);
            }

            // columns: plain node fields, physical tables (one join per table + node), EAV pivots (one per table + node + iid)
            var q = new RecipeQuery(); q.IdColumn = idColumn;
            var select = new List<string>(); var colExpr = new Dictionary<string, string>(StringComparer.Ordinal);
            select.Add(nodeOid["anchor"] + " AS " + idColumn); q.Columns.Add(idColumn); colExpr[idColumn] = nodeOid["anchor"];
            var tableAlias = new Dictionary<string, string>(StringComparer.Ordinal);
            var eavAlias = new Dictionary<string, string>(StringComparer.Ordinal);
            var eavCols = new Dictionary<string, List<string>>(StringComparer.Ordinal);
            var eavHead = new Dictionary<string, string>(StringComparer.Ordinal);
            int t = 0, e = 0;
            foreach (object o in List(r, "columns"))
            {
                var c = (Dictionary<string, object>)o;
                string name = Str(c, "name", null); CheckIdent(name, "column name");
                if (colExpr.ContainsKey(name)) { throw new Exception("column '" + name + "' defined twice"); }
                string node = Str(c, "node", "anchor");
                if (!nodeOid.ContainsKey(node)) { throw new Exception("column '" + name + "': node '" + node + "' not defined"); }
                string expr;
                string db = Str(c, "db", adb);
                if (c.ContainsKey("eav"))
                {
                    string kind = Str(c, "eav", null);
                    string tbl = kind == "double" ? "CoreDoubleAttribute" : kind == "bstr" ? "CoreBstrAttribute" : null;
                    if (tbl == null) { throw new Exception("column '" + name + "': eav must be double or bstr"); }
                    string iid = IidLiteral(Lookup(iids, Str(c, "iid", null), "iids.json"));
                    int dispid = Int(c, "dispid", -1); if (dispid < 0) { throw new Exception("column '" + name + "': dispid missing"); }
                    string key = tbl + "|" + db + "|" + node + "|" + iid;
                    string al;
                    if (!eavAlias.TryGetValue(key, out al))
                    {
                        al = "e" + (e++); eavAlias[key] = al; eavCols[key] = new List<string>();
                        eavHead[key] = String.Format("FROM {0}{1} WHERE iid = {2} GROUP BY oid) {3} ON {3}.oid = {4}", P(plant, db), tbl, iid, al, nodeOid[node]);
                    }
                    eavCols[key].Add(String.Format("MAX(CASE dispid WHEN {0} THEN value END) AS {1}", dispid, name));
                    expr = al + "." + name;
                }
                else if (c.ContainsKey("table"))
                {
                    string tbl = Str(c, "table", null), col = Str(c, "column", null), keyCol = Str(c, "key", "oid");
                    CheckIdent(tbl, "table"); CheckIdent(col, "column"); CheckIdent(keyCol, "key");
                    string key = tbl + "|" + db + "|" + node + "|" + keyCol;
                    string al;
                    if (!tableAlias.TryGetValue(key, out al))
                    {
                        al = "t" + (t++); tableAlias[key] = al;
                        joins.AppendFormat("LEFT JOIN {0}{1} {2} ON {2}.{3} = {4}\r\n", P(plant, db), tbl, al, keyCol, nodeOid[node]);
                    }
                    expr = al + "." + col;
                }
                else
                {
                    string field = Str(c, "field", "oid");
                    if (field == "oid") { expr = nodeOid[node]; }
                    else if (field == "relationName" && nodeRel.ContainsKey(node)) { expr = nodeRel[node]; }
                    else { throw new Exception("column '" + name + "': field must be oid, or relationName on a relation hop"); }
                }
                colExpr[name] = expr; select.Add(expr + " AS " + name); q.Columns.Add(name);
            }
            foreach (KeyValuePair<string, string> kv in eavAlias)
            {
                joins.AppendFormat("LEFT JOIN (SELECT oid, {0}\r\n    {1}\r\n", String.Join(", ", eavCols[kv.Key].ToArray()), eavHead[kv.Key]);
            }

            var where = new List<string>();
            where.Add("a.classid = " + anchorClass);
            if (liveMask > 0) { where.Add(String.Format("a.persistentFlag & {0} = 0", liveMask)); }
            int anchorConds = where.Count;
            var filterLabel = new List<string>(); var filterExpr = new List<string>();
            foreach (object o in List(r, "where"))
            {
                var w = (Dictionary<string, object>)o;
                string col = Str(w, "column", null);
                string ex; if (col == null || !colExpr.TryGetValue(col, out ex)) { throw new Exception("where: unknown column '" + col + "'"); }
                if (w.ContainsKey("like")) { where.Add(ex + " LIKE " + Quote(Str(w, "like", ""))); filterLabel.Add("filter " + col + " LIKE " + Quote(Str(w, "like", ""))); }
                else if (Bool(w, "notNull", false)) { where.Add(ex + " IS NOT NULL"); filterLabel.Add("filter " + col + " not null"); }
                else { throw new Exception("where on '" + col + "': give like or notNull"); }
                filterExpr.Add(ex);
            }

            string body = "FROM " + P(plant, adb) + "CoreBaseClass a\r\n" + joins + "WHERE " + String.Join("\r\n  AND ", where.ToArray());

            // trace: cumulative steps; "reached" = rows where the step's node oid (or the filtered column) is not null
            string allJoins = joins.ToString();
            Func<string, int, string, string> traceSql = (jn, nWhere, reached) =>
                "SELECT COUNT(*) AS [rows], COUNT(DISTINCT a.oid) AS [ids], COUNT(" + reached + ") AS [reached] FROM " + P(plant, adb) + "CoreBaseClass a\r\n" + jn +
                "WHERE " + String.Join("\r\n  AND ", where.GetRange(0, nWhere).ToArray());
            q.TraceLabels.Add("start class " + anchorClass + (liveMask > 0 ? ", live (flag " + liveMask + " clear)" : ""));
            q.TraceSql.Add(traceSql("", anchorConds, "a.oid"));
            for (int i = 0; i < stepLabel.Count; i++)
            {
                q.TraceLabels.Add(stepLabel[i]);
                q.TraceSql.Add(traceSql(allJoins.Substring(0, stepLen[i]), anchorConds, stepExpr[i]));
            }
            q.TraceLabels.Add("all column joins");
            q.TraceSql.Add(traceSql(allJoins, anchorConds, "a.oid"));
            for (int i = 0; i < filterLabel.Count; i++)
            {
                // reached = rows that have a value in the filtered column before the filter (all empty = the hop behind it)
                q.TraceLabels.Add(filterLabel[i] + " (reached = value present before it)");
                q.TraceSql.Add(traceSql(allJoins, anchorConds + i, filterExpr[i]));
                q.TraceLabels.Add(filterLabel[i] + " applied");
                q.TraceSql.Add(traceSql(allJoins, anchorConds + i + 1, "a.oid"));
            }
            q.Sql = "SELECT " + (top > 0 ? "TOP " + top + " " : "") + String.Join(",\r\n       ", select.ToArray()) + "\r\n" + body;
            var counts = new List<string>();
            counts.Add("COUNT(*) AS [rows]"); counts.Add("COUNT(DISTINCT q." + idColumn + ") AS [distinct " + idColumn + "]");
            for (int i = 1; i < q.Columns.Count; i++) { counts.Add("COUNT(q." + q.Columns[i] + ") AS [" + q.Columns[i] + "]"); }
            q.CountSql = "SELECT " + String.Join(", ", counts.ToArray()) + " FROM (SELECT " + String.Join(", ", select.ToArray()) + "\r\n" + body + ") q";
            return q;
        }

        // ---- helpers ------------------------------------------------------------------
        static string P(string plant, string db)
        {
            if (db != "MDB" && db != "CDB" && db != "RDB") { throw new Exception("db must be MDB, CDB or RDB (got '" + db + "')"); }
            return plant + "_" + db + ".dbo.";
        }
        static void CheckIdent(string s, string what)
        {
            if (s == null || !Ident.IsMatch(s)) { throw new Exception(what + ": '" + s + "' is not a plain identifier"); }
        }
        static string Guid(string s)
        {
            if (s == null || !GuidRx.IsMatch(s.Trim())) { throw new Exception("not a GUID: '" + s + "'"); }
            return s.Trim().ToLowerInvariant();
        }
        static string IidLiteral(string s)
        {
            string v = (s ?? "").Trim(); long n;
            if (GuidRx.IsMatch(v)) { return "'" + v + "'"; }
            if (Int64.TryParse(v, NumberStyles.Integer, CultureInfo.InvariantCulture, out n)) { return n.ToString(CultureInfo.InvariantCulture); }
            throw new Exception("iid must be a GUID or an integer: '" + s + "'");
        }
        static string Quote(string s) { return "'" + s.Replace("'", "''") + "'"; }
        static string Lookup(IDictionary<string, string> map, string alias, string file)
        {
            string v;
            if (alias == null || map == null || !map.TryGetValue(alias, out v)) { throw new Exception("alias '" + alias + "' not in " + file); }
            return v;
        }
        static string ClassId(object o)
        {
            string s = Convert.ToString(o, CultureInfo.InvariantCulture);
            int n;
            if (s.StartsWith("role:", StringComparison.Ordinal))
            {
                n = Atlas.Role(s.Substring(5));
                if (n < 0) { throw new Exception("classids.json has no role '" + s.Substring(5) + "'"); }
                return n.ToString(CultureInfo.InvariantCulture);
            }
            if (!Int32.TryParse(s, NumberStyles.Integer, CultureInfo.InvariantCulture, out n) || n <= 0) { throw new Exception("class must be a positive integer or role:<name> (got '" + s + "')"); }
            return n.ToString(CultureInfo.InvariantCulture);
        }
        static Dictionary<string, object> Obj(Dictionary<string, object> d, string k, bool need)
        {
            object o; if (d.TryGetValue(k, out o) && o is Dictionary<string, object>) { return (Dictionary<string, object>)o; }
            if (need) { throw new Exception("recipe: '" + k + "' missing"); }
            return new Dictionary<string, object>();
        }
        static object Val(Dictionary<string, object> d, string k, bool need)
        {
            object o; if (d.TryGetValue(k, out o) && o != null) { return o; }
            if (need) { throw new Exception("recipe: '" + k + "' missing"); }
            return null;
        }
        static System.Collections.IEnumerable List(Dictionary<string, object> d, string k)
        {
            object o; if (d.TryGetValue(k, out o) && o is System.Collections.IEnumerable && !(o is string)) { return (System.Collections.IEnumerable)o; }
            return new object[0];
        }
        static string Str(Dictionary<string, object> d, string k, string dflt)
        {
            object o; return d.TryGetValue(k, out o) && o != null ? Convert.ToString(o, CultureInfo.InvariantCulture) : dflt;
        }
        static int Int(Dictionary<string, object> d, string k, int dflt)
        {
            object o; return d.TryGetValue(k, out o) && o != null ? Convert.ToInt32(o, CultureInfo.InvariantCulture) : dflt;
        }
        static bool Bool(Dictionary<string, object> d, string k, bool dflt)
        {
            object o; return d.TryGetValue(k, out o) && o is bool ? (bool)o : dflt;
        }
    }
}
