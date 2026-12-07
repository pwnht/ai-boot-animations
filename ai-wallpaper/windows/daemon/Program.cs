using System;
using System.IO;
using System.Threading;
using System.Windows.Forms;

namespace AIWallpaperDaemon
{
    internal static class Program
    {
        [STAThread]
        private static void Main(string[] args)
        {
            string exeDir = AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar);
            string rootDir = Directory.GetParent(exeDir).FullName;
            Logger.Init(Path.Combine(exeDir, "daemon.log"));

            bool testCycle = false;
            bool playNow = false;
            bool onLogon = false;
            bool probeState = false;
            string playTheme = null;
            if (args != null)
            {
                for (int i = 0; i < args.Length; i++)
                {
                    if (string.Equals(args[i], "--test-cycle", StringComparison.OrdinalIgnoreCase))
                        testCycle = true;
                    else if (string.Equals(args[i], "--on-logon", StringComparison.OrdinalIgnoreCase))
                        onLogon = true;
                    else if (string.Equals(args[i], "--probe-state", StringComparison.OrdinalIgnoreCase))
                        probeState = true;
                    else if (string.Equals(args[i], "--play-now", StringComparison.OrdinalIgnoreCase))
                    {
                        playNow = true;
                        if (i + 1 < args.Length && !args[i + 1].StartsWith("--"))
                            playTheme = args[++i];
                    }
                }
            }

            if (probeState)
            {
                string detail;
                bool locked = SessionState.IsCurrentSessionLocked(out detail);
                Logger.Log("ProbeState: locked=" + locked + " [" + detail + "]");
                return;
            }

            if (playNow)
            {
                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.ThreadException += (s, e) => Logger.Log("PlayNow ThreadException: " + e.Exception);
                using (var watcher = new SessionWatcherForm(rootDir, true, false))
                {
                    var t = new System.Windows.Forms.Timer { Interval = 10 };
                    t.Tick += (s, e) => { t.Stop(); watcher.PlayNow(playTheme); };
                    t.Start();
                    Application.Run(watcher);
                }
                return;
            }

            bool createdNew;
            using (var mutex = new Mutex(true, @"Local\AIWallpaperUnlockDaemon_v1", out createdNew))
            {
                if (!createdNew && !testCycle)
                {
                    Logger.Log("Another instance is already running; exiting (onLogon=" + onLogon + ").");
                    return;
                }

                Application.EnableVisualStyles();
                Application.SetCompatibleTextRenderingDefault(false);
                Application.ThreadException += (s, e) => Logger.Log("ThreadException: " + e.Exception);

                using (var watcher = new SessionWatcherForm(rootDir, false, onLogon && !testCycle))
                {
                    if (testCycle)
                    {
                        var t1 = new System.Windows.Forms.Timer { Interval = 200 };
                        t1.Tick += (s, e) =>
                        {
                            t1.Stop();
                            watcher.HandleSessionLock("TEST_LOCK");
                            var t2 = new System.Windows.Forms.Timer { Interval = 1000 };
                            t2.Tick += (s2, e2) =>
                            {
                                t2.Stop();
                                watcher.HandleSessionUnlock("TEST_UNLOCK");
                                var t3 = new System.Windows.Forms.Timer { Interval = 5000 };
                                t3.Tick += (s3, e3) =>
                                {
                                    t3.Stop();
                                    Application.Exit();
                                };
                                t3.Start();
                            };
                            t2.Start();
                        };
                        t1.Start();
                    }

                    Application.Run(watcher);
                }
            }
        }
    }
}
