using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace AIWallpaperDaemon
{
    public sealed class SessionWatcherForm : Form
    {
        private const int WM_WTSSESSION_CHANGE = 0x02B1;
        private const int WTS_SESSION_LOCK = 0x7;
        private const int WTS_SESSION_UNLOCK = 0x8;
        private const int NOTIFY_FOR_THIS_SESSION = 0;

        [DllImport("wtsapi32.dll", SetLastError = true)]
        private static extern bool WTSRegisterSessionNotification(IntPtr hWnd, int dwFlags);

        [DllImport("wtsapi32.dll", SetLastError = true)]
        private static extern bool WTSUnRegisterSessionNotification(IntPtr hWnd);

        private readonly string _rootDir;
        private readonly bool _oneShot;
        private readonly bool _onLogon;
        private readonly CurtainForm _curtain;
        private readonly MpvController _mpv;
        private readonly Timer _watchdog;
        private readonly Timer _logonUnlockPoller;
        private bool _registered;
        private bool _awaitingLogonUnlock;
        private bool _logonHandled;
        private DateTime _unlockStartedUtc = DateTime.MinValue;

        public SessionWatcherForm(string rootDir, bool oneShot, bool onLogon)
        {
            _rootDir = rootDir;
            _oneShot = oneShot;
            _onLogon = onLogon;
            ShowInTaskbar = false;
            FormBorderStyle = FormBorderStyle.None;
            WindowState = FormWindowState.Minimized;
            Opacity = 0;
            Size = new System.Drawing.Size(0, 0);

            _curtain = new CurtainForm(DismissAll);
            _mpv = new MpvController(OnPlaybackEnded);

            _watchdog = new Timer { Interval = 250 };
            _watchdog.Tick += OnWatchdogTick;

            _logonUnlockPoller = new Timer { Interval = 250 };
            _logonUnlockPoller.Tick += OnLogonUnlockPollTick;
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            if (!_oneShot)
            {
                _registered = WTSRegisterSessionNotification(Handle, NOTIFY_FOR_THIS_SESSION);
                Logger.Log("SessionWatcher started; WTSRegister=" + _registered + " onLogon=" + _onLogon);
                if (_onLogon && !_logonHandled)
                {
                    _logonHandled = true;
                    var initTimer = new Timer { Interval = 10 };
                    initTimer.Tick += (s, ev) =>
                    {
                        initTimer.Stop();
                        initTimer.Dispose();
                        HandleOnLogon();
                    };
                    initTimer.Start();
                }
            }
        }

        protected override void SetVisibleCore(bool value)
        {
            if (!IsHandleCreated)
            {
                CreateHandle();
            }
            base.SetVisibleCore(false);
        }

        protected override void WndProc(ref Message m)
        {
            if (!_oneShot && m.Msg == WM_WTSSESSION_CHANGE)
            {
                int reason = m.WParam.ToInt32();
                if (reason == WTS_SESSION_LOCK)
                {
                    HandleSessionLock("SESSION_LOCK");
                }
                else if (reason == WTS_SESSION_UNLOCK)
                {
                    HandleSessionUnlock("SESSION_UNLOCK");
                }
            }
            base.WndProc(ref m);
        }

        private void HandleOnLogon()
        {
            IntroConfig cfg = IntroConfig.Load(_rootDir);
            if (!cfg.UnlockIntro)
            {
                Logger.Log("Event: ON_LOGON skipped (UnlockIntro=False)");
                return;
            }

            SessionState.WaitForAudioServiceReady(3000);

            string detail;
            bool locked = SessionState.IsCurrentSessionLocked(out detail);
            Logger.Log("Event: ON_LOGON locked=" + locked + " Theme=" + cfg.LockTheme + " [" + detail + "]");

            if (locked)
            {
                _awaitingLogonUnlock = true;
                HandleSessionLock("ON_LOGON_PRE_STAGE");
                _logonUnlockPoller.Start();
            }
            else
            {
                HandleSessionUnlock("ON_LOGON_IMMEDIATE");
            }
        }

        private void OnLogonUnlockPollTick(object sender, EventArgs e)
        {
            if (!_awaitingLogonUnlock)
            {
                _logonUnlockPoller.Stop();
                return;
            }
            string detail;
            if (!SessionState.IsCurrentSessionLocked(out detail))
            {
                Logger.Log("Logon unlock detected via state poll [" + detail + "]");
                HandleSessionUnlock("ON_LOGON_POLL_UNLOCK");
            }
        }

        public void HandleSessionLock(string source = "SESSION_LOCK")
        {
            IntroConfig cfg = IntroConfig.Load(_rootDir);
            Logger.Log("Event: " + source + " UnlockIntro=" + cfg.UnlockIntro + " Theme=" + cfg.LockTheme);
            _watchdog.Stop();
            if (!cfg.UnlockIntro)
            {
                _awaitingLogonUnlock = false;
                _logonUnlockPoller.Stop();
                _mpv.Cancel();
                _curtain.HideCover();
                return;
            }

            _curtain.ShowCover(false);
            _mpv.PreStage(cfg, _curtain.VideoHostHandle);
        }

        public void HandleSessionUnlock(string source = "SESSION_UNLOCK")
        {
            _awaitingLogonUnlock = false;
            _logonUnlockPoller.Stop();

            if (_mpv.IsPlaying || (DateTime.UtcNow - _unlockStartedUtc).TotalSeconds < 2.5)
            {
                Logger.Log("Ignoring duplicate unlock event (" + source + "); intro already active.");
                return;
            }

            IntroConfig cfg = IntroConfig.Load(_rootDir);
            Logger.Log("Event: " + source + " UnlockIntro=" + cfg.UnlockIntro + " Theme=" + cfg.LockTheme);
            if (!cfg.UnlockIntro)
            {
                DismissAll();
                return;
            }

            _curtain.ShowCover(true);
            _unlockStartedUtc = DateTime.UtcNow;
            bool ok = _mpv.ResumeOrStart(cfg, _curtain.VideoHostHandle);
            if (!ok)
            {
                DismissAll();
                return;
            }
            _watchdog.Start();
        }

        public void PlayNow(string themeOverride)
        {
            IntroConfig cfg = IntroConfig.Load(_rootDir);
            if (!string.IsNullOrWhiteSpace(themeOverride))
            {
                string themeDir = Path.Combine(_rootDir, "themes", themeOverride.Trim());
                string intro = Path.Combine(themeDir, "intro.mp4");
                if (File.Exists(intro))
                {
                    cfg.LockTheme = themeOverride.Trim();
                    cfg.IntroVideoPath = intro;
                    cfg.BgmPath = null;
                    foreach (string ext in new[] { "mp3", "flac", "ogg", "wav", "m4a" })
                    {
                        string cand = Path.Combine(themeDir, "bgm." + ext);
                        if (File.Exists(cand)) { cfg.BgmPath = cand; break; }
                    }
                }
            }
            _curtain.ShowCover(true);
            _unlockStartedUtc = DateTime.UtcNow;
            bool ok = _mpv.ResumeOrStart(cfg, _curtain.VideoHostHandle);
            if (!ok)
            {
                DismissAll();
                return;
            }
            _watchdog.Start();
        }

        private void OnWatchdogTick(object sender, EventArgs e)
        {
            double elapsed = (DateTime.UtcNow - _unlockStartedUtc).TotalSeconds;
            if (elapsed <= 3.0 && _mpv.IsPlaying)
            {
                _curtain.ReassertTopMost();
            }
            if (!_mpv.IsRunning && elapsed > 0.6)
            {
                DismissAll();
                return;
            }
            if (elapsed > 45.0)
            {
                Logger.Log("Watchdog max duration hit; dismissing.");
                DismissAll();
            }
        }

        private void OnPlaybackEnded()
        {
            Logger.Log("mpv playback ended; hiding curtain.");
            SafeInvoke(DismissAll);
        }

        private void DismissAll()
        {
            _awaitingLogonUnlock = false;
            _logonUnlockPoller.Stop();
            _watchdog.Stop();
            _mpv.Cancel();
            _curtain.HideCover();
            if (_oneShot)
            {
                Application.Exit();
            }
        }

        private void SafeInvoke(Action action)
        {
            if (IsDisposed || !IsHandleCreated) return;
            try
            {
                if (InvokeRequired) BeginInvoke(action);
                else action();
            }
            catch { }
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing)
            {
                _logonUnlockPoller.Stop();
                _logonUnlockPoller.Dispose();
                _watchdog.Stop();
                _watchdog.Dispose();
                _mpv.Dispose();
                _curtain.Dispose();
                if (_registered && IsHandleCreated)
                {
                    WTSUnRegisterSessionNotification(Handle);
                    _registered = false;
                }
            }
            base.Dispose(disposing);
        }
    }
}
