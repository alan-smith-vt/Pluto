// Progress.cs -- a bar for the long steps of a command, in the look of the .anl reader's (ProgressBar in
// scripts\lib\Types.cs, which is in the Pluto lib; Refresh config and Run calcs do not load that lib, so the look is
// made again here):
//
//   Reading the templates
//   [##########------------------------------] 34/133 (25.6%) ETA:0:42  Brace Batch.xlsx
//
// One bar at a time. A bar is known by a key ("harvest", "tabs", "write", "check", "expand", "run"): a loop that
// several commands share (XlsxWriter.Write) moves a bar only when it is the one begun for it, and does nothing
// otherwise. The bar is drawn on one line that is written again in place, so it is only drawn on a console: where
// the output is redirected (the tests, a log file) nothing at all is printed, and every other line is as it was.
// A line printed while a bar is up goes above it: Hide, print, Unhide.
// C# 5 (Windows PowerShell 5.1 Add-Type, warnings are errors).

using System;
using System.Globalization;
using System.IO;
using System.Text;

namespace CalcFlow
{
    public static class Progress
    {
        public static bool Enabled;              // bars are drawn (Auto: on a console)
        public static TextWriter Out;            // where to (null: the console); a test gives its own
        public static int Width;                 // the line's width (0: the console's); a test gives its own
        public static double MinGap = 0.1;       // seconds between two drawings of a bar that only moved

        // the bar is 40 wide, less on a console too narrow for it and the numbers beside it
        static int Bar { get { return Math.Max(10, Math.Min(40, Columns() - 45)); } }
        static string _key, _text = "";
        static int _total, _done, _extra, _last;
        static bool _first, _hidden;
        static DateTime _start, _drawn;

        // on for a command run on a console; CALCFLOW_PROGRESS = 0 turns the bars off, 1 on whatever the output is
        public static void Auto()
        {
            string env = Environment.GetEnvironmentVariable("CALCFLOW_PROGRESS") ?? "";
            if (env == "0") { Enabled = false; return; }
            if (env == "1") { Enabled = true; return; }
            try { Enabled = !Console.IsOutputRedirected; }
            catch { Enabled = false; }
        }

        static TextWriter W { get { return Out ?? Console.Out; } }

        static int Columns()
        {
            if (Width > 0) return Width;
            try { int w = Console.WindowWidth; return w >= 40 ? w : 100; }
            catch { return 100; }
        }

        // a bar of total steps under its title (no bar for nothing to do); a bar still up is ended first
        public static void Begin(string key, string title, int total)
        {
            if (_key != null) End(_key);
            if (!Enabled || total <= 0) return;
            _key = key; _total = total; _done = 0; _extra = 0; _text = ""; _last = 0; _first = true; _hidden = false;
            _start = DateTime.UtcNow;
            W.WriteLine(title);
            Draw(true);
            _drawn = DateTime.MinValue;       // what is worked on first is said at once
        }

        // the next one is being worked on (text: its name); the one before it is done
        public static void Next(string key, string text)
        {
            if (_key == null || _key != key) return;
            if (_first) _first = false; else if (_done < _total) _done++;
            _extra = 0;
            _text = text ?? "";
            Draw(false);
        }

        // one more is done (of the ones a Peek showed ahead, when there are any: the bar does not step back)
        public static void Step(string key)
        {
            if (_key == null || _key != key) return;
            if (_done < _total) _done++;
            if (_extra > 0) _extra--;
            Draw(false);
        }

        // what is being worked on, without counting
        public static void Note(string key, string text)
        {
            if (_key == null || _key != key) return;
            _text = text ?? "";
            Draw(false);
        }

        // where a step that counts many at once stands: extra of them are done beyond the ones counted (a batch
        // being calculated). The next Step or Next counts for real.
        public static void Peek(string key, int extra, string text)
        {
            if (_key == null || _key != key) return;
            _extra = Math.Max(0, Math.Min(extra, _total - _done));
            _text = text ?? "";
            Draw(false);
        }

        // the bar is full, with the time it took; the line is closed
        public static void End(string key)
        {
            if (_key == null || _key != key) return;
            _done = _total; _extra = 0;
            string line = "[" + new string('#', Bar) + "] " + N(_total) + "/" + N(_total) + " (100.0%) " + Time((DateTime.UtcNow - _start).TotalSeconds) + " total";
            Write(line);
            W.WriteLine();
            _key = null; _last = 0;
        }

        // the command stopped on an error while a bar was up: its line is closed where it stands
        public static void Close()
        {
            if (_key == null) return;
            if (!_hidden) W.WriteLine();
            _key = null; _last = 0; _hidden = false;
        }

        // a line is about to be printed: the bar's line is cleared for it
        public static void Hide()
        {
            if (_key == null || _hidden) return;
            W.Write("\r" + new string(' ', _last) + "\r");
            W.Flush();
            _hidden = true;
        }

        // the line is printed: the bar is drawn again under it
        public static void Unhide()
        {
            if (_key == null || !_hidden) return;
            _hidden = false; _last = 0;
            Draw(true);
        }

        static void Draw(bool now)
        {
            if (_key == null || _hidden) return;
            DateTime t = DateTime.UtcNow;
            if (!now && (t - _drawn).TotalSeconds < MinGap) return;
            _drawn = t;
            int at = Math.Min(_total, _done + _extra), bar = Bar;
            int filled = (int)((long)at * bar / _total);
            double secs = (t - _start).TotalSeconds;
            string eta = at > 0 && at < _total ? " ETA:" + Time(secs / at * (_total - at)) : "";
            string line = "[" + new string('#', filled) + new string('-', bar - filled) + "] " + N(at) + "/" + N(_total) +
                " (" + (100.0 * at / _total).ToString("F1", CultureInfo.InvariantCulture) + "%)" + eta + (_text.Length > 0 ? "  " + _text : "");
            Write(line);
        }

        // the line in place of the one before it: cut to the width (a line that wraps cannot be written over), and
        // padded over what the longer line before it left
        static void Write(string line)
        {
            int max = Columns() - 1;
            if (line.Length > max) line = line.Substring(0, Math.Max(0, max - 3)) + "...";
            var sb = new StringBuilder("\r").Append(line);
            if (_last > line.Length) sb.Append(' ', _last - line.Length);
            _last = line.Length;
            W.Write(sb.ToString());
            W.Flush();
        }

        static string N(int n) { return n.ToString(CultureInfo.InvariantCulture); }

        // 42s, 3:07, 1:02:15
        static string Time(double seconds)
        {
            if (double.IsNaN(seconds) || double.IsInfinity(seconds) || seconds < 0) seconds = 0;
            int s = (int)Math.Round(seconds);
            if (s < 60) return N(s) + "s";
            if (s < 3600) return N(s / 60) + ":" + (s % 60).ToString("00", CultureInfo.InvariantCulture);
            return N(s / 3600) + ":" + (s / 60 % 60).ToString("00", CultureInfo.InvariantCulture) + ":" + (s % 60).ToString("00", CultureInfo.InvariantCulture);
        }
    }
}
