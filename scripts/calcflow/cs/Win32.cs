// Copied from pipe-review (src/cs/Win32.cs at d4b33aa, 2026-11-06) for CalcFlow; namespace PipeReview -> CalcFlow.
// Win32.cs -- the process id behind an Excel window handle (Application.Hwnd), so the tool can stop exactly the
// Excel instance it started and never one the engineer has open. Windows only; never called elsewhere.
//
// MacroWatcher (2026-12-07) -- answers the windows a template's macro opens while it writes a model, so that the
// macro can be run by the tool with the template unchanged (stages\Write-Models.ps1). A macro run through
// Application.Run holds the calling thread until it ends, so the windows are answered from a thread of the
// watcher's own. It looks only at the windows of the one Excel the stage started, and only at those that were not
// there when it began. What it does, and nothing more:
//   a dialog with a box to type in (the Save As window)   the model's full path is put in the box and the dialog's
//                                                         default button (Save) is pressed, once; Save is not pressed
//                                                         unless the box then holds that path
//                                                         (only once the macro has been started: Armed)
//   a dialog with one button and no box (a message)       its text is logged and the button is pressed
//   anything else that waits for an answer                not guessed at: a second file window, a message with
//                                                         several buttons, a form of the workbook's own. The watcher
//                                                         stops that Excel, and says which window it was.
// Every window it sees is logged, so that a failure on a machine says what the macro showed.
// How: a dialog is judged once its controls have stopped changing (a file window fills itself in after it shows), and
// one that is not understood is given a few seconds before it counts as not answered. Nothing here waits on Excel:
// titles are read without a message, texts with a time limit, and a button is pressed by posting the dialog the
// command the button itself would send, so a busy or stuck Excel cannot hold the watcher (or its own deadlines).

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

namespace CalcFlow
{
    public static class Win32
    {
        [DllImport("user32.dll", SetLastError = true)]
        static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);

        public static int ProcessIdOfWindow(long hwnd)
        {
            uint pid;
            GetWindowThreadProcessId(new IntPtr(hwnd), out pid);
            return (int)pid;
        }
    }

    public sealed class MacroWatcher
    {
        delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);

        [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr lParam);
        [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr lParam);
        [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
        [DllImport("user32.dll")] static extern bool IsWindow(IntPtr hWnd);
        [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hWnd);
        [DllImport("user32.dll")] static extern IntPtr GetParent(IntPtr hWnd);
        [DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr hWnd);
        [DllImport("user32.dll")] static extern IntPtr GetDlgItem(IntPtr dialog, int id);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr hWnd, StringBuilder text, int max);
        [DllImport("user32.dll", EntryPoint = "GetWindowTextW", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int max);
        [DllImport("user32.dll", EntryPoint = "GetWindowLongW")] static extern int GetWindowLong(IntPtr hWnd, int index);
        [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW", CharSet = CharSet.Unicode)] static extern IntPtr SendText(IntPtr hWnd, uint message, IntPtr wParam, string text, uint flags, uint milliseconds, out IntPtr result);
        [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW", CharSet = CharSet.Unicode)] static extern IntPtr ReadText(IntPtr hWnd, uint message, IntPtr wParam, StringBuilder text, uint flags, uint milliseconds, out IntPtr result);
        [DllImport("user32.dll", EntryPoint = "PostMessageW")] static extern bool Post(IntPtr hWnd, uint message, IntPtr wParam, IntPtr lParam);

        const uint WM_SETTEXT = 0x000C, WM_GETTEXT = 0x000D, WM_COMMAND = 0x0111, BM_CLICK = 0x00F5, SMTO_ABORTIFHUNG = 0x0002;
        const int GWL_STYLE = -16, IDOK = 1;
        // the classes of windows that wait for an answer: a standard dialog; a form of the workbook's own; Office's own
        const string Dialog = "#32770";
        static readonly string[] Forms = { "ThunderDFrame", "ThunderXFrame", "bosa_sdm_", "NUIDialog" };

        sealed class Sight { public DateTime First, Since; public int Children; }
        sealed class Pressed { public IntPtr Window; public DateTime At; public string What; }

        readonly int _pid;
        readonly string _path;
        readonly object _lock = new object();
        readonly List<string> _log = new List<string>();
        readonly HashSet<IntPtr> _before = new HashSet<IntPtr>(), _done = new HashSet<IntPtr>();
        readonly Dictionary<IntPtr, Sight> _sight = new Dictionary<IntPtr, Sight>();
        readonly List<Pressed> _pressed = new List<Pressed>();
        Thread _thread;
        DateTime _started;
        volatile bool _stop;

        public bool Aborted { get; private set; }       // a window was not answered, and that Excel was stopped
        public string Why { get; private set; }         // which window, in words
        public int FileWindows { get; private set; }    // Save As windows answered (one at most)
        public int Messages { get; private set; }       // one-button messages answered
        public double SettleSeconds = 0.5;              // a dialog is judged once its controls have not changed this long
        public int WaitSeconds = 4;                     // a dialog that is not understood is given this long to finish drawing
        public int StuckSeconds = 20;                   // a window still there this long after its button was pressed: not guessed at
        public int MaxSeconds = 300;                    // a macro that has not ended by then is stopped
        // set once the macro is started: the path is typed only into a window the macro opened, never into one that
        // asks for something while the workbook opens (a password ...)
        public volatile bool Armed;

        // processId: the Excel the stage started. savePath: the model's full path, typed into the Save As window.
        public MacroWatcher(int processId, string savePath)
        {
            _pid = processId;
            _path = savePath ?? "";
            Why = "";
        }

        public string[] Log { get { lock (_lock) return _log.ToArray(); } }

        static string N(int n) { return n.ToString(System.Globalization.CultureInfo.InvariantCulture); }

        void Say(string line) { lock (_lock) _log.Add(DateTime.Now.ToString("HH:mm:ss", System.Globalization.CultureInfo.InvariantCulture) + "  " + line); }

        // the windows that are there now are not the macro's
        public void Start()
        {
            foreach (IntPtr w in TopWindows()) _before.Add(w);
            Say("watching the windows of process " + N(_pid) + " (" + N(_before.Count) + " there already)");
            _started = DateTime.UtcNow;
            _thread = new Thread(Loop);
            _thread.IsBackground = true;
            _thread.Start();
        }

        public void Stop()
        {
            _stop = true;
            if (_thread != null) _thread.Join(8000);
            Say("stopped watching: " + N(FileWindows) + " file window(s) and " + N(Messages) + " message(s) answered" + (Aborted ? "; " + Why : ""));
        }

        void Loop()
        {
            while (!_stop)
            {
                try { Look(); }
                catch (Exception ex) { Say("the watcher could not look: " + ex.Message); }
                Thread.Sleep(200);
            }
        }

        List<IntPtr> TopWindows()
        {
            var list = new List<IntPtr>();
            EnumProc each = (h, l) =>
            {
                uint pid;
                GetWindowThreadProcessId(h, out pid);
                if (pid == (uint)_pid && IsWindowVisible(h)) list.Add(h);
                return true;
            };
            EnumWindows(each, IntPtr.Zero);
            GC.KeepAlive(each);
            return list;
        }

        static List<IntPtr> Children(IntPtr parent)
        {
            var list = new List<IntPtr>();
            EnumProc each = (h, l) => { list.Add(h); return true; };
            EnumChildWindows(parent, each, IntPtr.Zero);
            GC.KeepAlive(each);
            return list;
        }

        static string Class(IntPtr h)
        {
            var sb = new StringBuilder(256);
            GetClassName(h, sb, sb.Capacity);
            return sb.ToString();
        }

        static string OneLine(string s) { return (s ?? "").Replace("\r", " ").Replace("\n", " ").Trim(); }

        // a window's caption, read without sending it a message (a busy Excel does not answer one)
        static string Title(IntPtr h)
        {
            var sb = new StringBuilder(512);
            GetWindowText(h, sb, sb.Capacity);
            return OneLine(sb.ToString());
        }

        // the text of a control of a dialog, asked for with a time limit
        static string Text(IntPtr h)
        {
            var sb = new StringBuilder(2048);
            IntPtr got;
            if (ReadText(h, WM_GETTEXT, new IntPtr(sb.Capacity), sb, SMTO_ABORTIFHUNG, 1500, out got) == IntPtr.Zero) return Title(h);
            return OneLine(sb.ToString());
        }

        // a button is pressed by posting its dialog the command the button would send: it does not wait for the dialog
        // (which may open another window before it answers), and it does not need the dialog to be the active window
        static void Press(IntPtr dialog, IntPtr button)
        {
            int id = GetDlgCtrlID(button);
            if (id != 0) Post(dialog, WM_COMMAND, new IntPtr(id & 0xFFFF), button);
            else Post(button, BM_CLICK, IntPtr.Zero, IntPtr.Zero);
        }

        void Look()
        {
            DateTime now = DateTime.UtcNow;
            if ((now - _started).TotalSeconds > MaxSeconds) { Abort("the macro had not ended after " + N(MaxSeconds) + " seconds"); return; }
            // a window that does not close after its button was pressed (a Save As window with a path it does not take ...)
            for (int i = _pressed.Count - 1; i >= 0; i--)
            {
                Pressed p = _pressed[i];
                if (!IsWindow(p.Window) || !IsWindowVisible(p.Window)) { _pressed.RemoveAt(i); continue; }
                if ((now - p.At).TotalSeconds > StuckSeconds) { Abort(p.What + " was still there " + N(StuckSeconds) + " seconds after its button was pressed"); return; }
            }
            foreach (IntPtr w in TopWindows())
            {
                if (_stop) return;
                if (_before.Contains(w) || _done.Contains(w)) continue;
                string cls = Class(w);
                if (cls != Dialog)
                {
                    _done.Add(w);
                    string title = Title(w);
                    bool form = false;
                    foreach (string f in Forms) if (cls.StartsWith(f, StringComparison.OrdinalIgnoreCase)) form = true;
                    Say("window '" + title + "' (" + cls + ")" + (form ? "" : ": not a dialog, left alone"));
                    if (form) { Abort("the macro opened a window of its own, '" + title + "' (" + cls + "), which is not answered for you"); return; }
                    continue;
                }
                // a dialog is judged once its controls have stopped changing
                int count = Children(w).Count;
                Sight s;
                if (!_sight.TryGetValue(w, out s))
                {
                    s = new Sight();
                    s.First = now; s.Since = now; s.Children = count;
                    _sight[w] = s;
                    continue;
                }
                if (count != s.Children) { s.Children = count; s.Since = now; continue; }
                if ((now - s.Since).TotalSeconds < SettleSeconds) continue;
                Answer(w, Title(w), (now - s.First).TotalSeconds >= WaitSeconds);
                if (Aborted) return;
            }
        }

        // waited: the dialog has been there long enough that what it shows is all it will show
        void Answer(IntPtr dialog, string title, bool waited)
        {
            IntPtr box = IntPtr.Zero, boxInCombo = IntPtr.Zero;
            var buttons = new List<IntPtr>();
            var words = new List<string>();
            foreach (IntPtr c in Children(dialog))
            {
                if (!IsWindowVisible(c)) continue;
                string cls = Class(c);
                if (cls.Equals("Edit", StringComparison.OrdinalIgnoreCase))
                {
                    if (box == IntPtr.Zero) box = c;
                    // (the box of a file window's name sits inside a combo box: that one, where there is one)
                    if (boxInCombo == IntPtr.Zero && Class(GetParent(c)).StartsWith("ComboBox", StringComparison.OrdinalIgnoreCase)) boxInCombo = c;
                }
                else if (cls.Equals("Button", StringComparison.OrdinalIgnoreCase))
                {
                    // push buttons only: a check box or a group frame is a Button too
                    if ((GetWindowLong(c, GWL_STYLE) & 0xF) <= 1) buttons.Add(c);
                }
                else if (cls.Equals("Static", StringComparison.OrdinalIgnoreCase))
                {
                    string t = Text(c);
                    if (t.Length > 0) words.Add(t);
                }
            }
            var labels = new List<string>();
            foreach (IntPtr b in buttons) labels.Add(Text(b).Replace("&", ""));
            string says = string.Join(" ", words.ToArray());
            if (boxInCombo != IntPtr.Zero) box = boxInCombo;

            if (box != IntPtr.Zero)
            {
                if (!Armed)
                {
                    if (!waited) return;
                    _done.Add(dialog);
                    Say("window '" + title + "': \"" + says + "\", asks for something to be typed before the macro was started (buttons: " + string.Join(", ", labels.ToArray()) + ")");
                    Abort("a window asked for something to be typed before the macro was started ('" + title + "': \"" + says + "\"), which is not answered for you");
                    return;
                }
                if (FileWindows > 0)
                {
                    _done.Add(dialog);
                    Say("a second file window, '" + title + "'");
                    Abort("the macro opened a second file window ('" + title + "'): only the first is answered");
                    return;
                }
                IntPtr save = GetDlgItem(dialog, IDOK);
                if (save == IntPtr.Zero || !IsWindowVisible(save))
                {
                    if (!waited) return;
                    _done.Add(dialog);
                    Say("file window '" + title + "': no default button found (buttons: " + string.Join(", ", labels.ToArray()) + ")");
                    Abort("the file window '" + title + "' has no Save button the tool can find");
                    return;
                }
                IntPtr sent;
                bool took = SendText(box, WM_SETTEXT, IntPtr.Zero, _path, SMTO_ABORTIFHUNG, 5000, out sent) != IntPtr.Zero;
                string typed = took ? Text(box) : "";
                // Save is pressed only on the model's own path: a box that did not take it would save under another name
                if (!string.Equals(typed, _path, StringComparison.OrdinalIgnoreCase))
                {
                    if (!waited) return;
                    _done.Add(dialog);
                    Say("file window '" + title + "': the box did not take " + _path + " (it holds '" + typed + "')");
                    Abort("the file window '" + title + "' did not take the model's path, so Save was not pressed");
                    return;
                }
                _done.Add(dialog);
                Say("file window '" + title + "': typed " + _path + ", pressed '" + Text(save).Replace("&", "") + "'");
                FileWindows++;
                Remember(dialog, "the file window '" + title + "'");
                Press(dialog, save);
                return;
            }
            if (buttons.Count == 1)
            {
                _done.Add(dialog);
                Say("message '" + title + "': \"" + says + "\", pressed '" + labels[0] + "'");
                Messages++;
                Remember(dialog, "the message '" + title + "'");
                Press(dialog, buttons[0]);
                return;
            }
            // (a file window shows its buttons before its box: several buttons and no box yet is looked at again)
            if (!waited) return;
            _done.Add(dialog);
            if (buttons.Count == 0) { Say("window '" + title + "' (" + Dialog + "): \"" + says + "\", nothing to press, left alone"); return; }
            Say("message '" + title + "': \"" + says + "\", buttons: " + string.Join(", ", labels.ToArray()));
            Abort("the macro showed a message that asks for a choice ('" + title + "': \"" + says + "\"; " + string.Join(" / ", labels.ToArray()) + "), which is not answered for you");
        }

        void Remember(IntPtr window, string what)
        {
            var p = new Pressed();
            p.Window = window; p.At = DateTime.UtcNow; p.What = what;
            _pressed.Add(p);
        }

        // that Excel is stopped: the macro's call ends with an error, and the stage puts things back
        void Abort(string why)
        {
            Aborted = true;
            Why = why;
            _stop = true;
            Say("not answered: " + why + ". Stopping that Excel.");
            try { Process.GetProcessById(_pid).Kill(); }
            catch (ArgumentException) { }
            catch (InvalidOperationException) { }
            catch (System.ComponentModel.Win32Exception) { }
        }
    }
}
