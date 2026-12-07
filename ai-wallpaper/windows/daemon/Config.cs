using System;
using System.Collections.Generic;
using System.IO;
using System.Web.Script.Serialization;

namespace AIWallpaperDaemon
{
    public sealed class IntroConfig
    {
        public string RootDir { get; set; }
        public string LockTheme { get; set; }
        public bool UnlockIntro { get; set; }
        public int IntroVolume { get; set; }
        public bool BgmEnabled { get; set; }
        public int BgmVolume { get; set; }
        public string IntroVideoPath { get; set; }
        public string BgmPath { get; set; }
        public string InputConfPath { get; set; }
        public string MpvExePath { get; set; }

        public static IntroConfig Load(string rootDir)
        {
            var cfg = new IntroConfig
            {
                RootDir = rootDir,
                LockTheme = "antigravity",
                UnlockIntro = true,
                IntroVolume = 80,
                BgmEnabled = true,
                BgmVolume = 85,
                InputConfPath = Path.Combine(rootDir, "lib", "intro-input.conf"),
                MpvExePath = FindMpvExe()
            };

            string statePath = Path.Combine(rootDir, "state.json");
            if (File.Exists(statePath))
            {
                try
                {
                    var js = new JavaScriptSerializer();
                    var dict = js.Deserialize<Dictionary<string, object>>(File.ReadAllText(statePath));
                    if (dict != null)
                    {
                        object v;
                        if (dict.TryGetValue("LockTheme", out v) && v != null && !string.IsNullOrWhiteSpace(v.ToString()))
                            cfg.LockTheme = v.ToString().Trim();
                        if (dict.TryGetValue("UnlockIntro", out v) && v != null)
                            cfg.UnlockIntro = Convert.ToBoolean(v);
                        if (dict.TryGetValue("IntroVolume", out v) && v != null)
                            cfg.IntroVolume = Clamp(Convert.ToInt32(v), 0, 100);
                        if (dict.TryGetValue("BgmEnabled", out v) && v != null)
                            cfg.BgmEnabled = Convert.ToBoolean(v);
                        if (dict.TryGetValue("BgmVolume", out v) && v != null)
                            cfg.BgmVolume = Clamp(Convert.ToInt32(v), 0, 100);
                    }
                }
                catch (Exception ex)
                {
                    Logger.Log("Config load warning: " + ex.Message);
                }
            }

            string themeDir = Path.Combine(rootDir, "themes", cfg.LockTheme);
            cfg.IntroVideoPath = Path.Combine(themeDir, "intro.mp4");
            cfg.BgmPath = FindBgm(themeDir);
            return cfg;
        }

        private static string FindBgm(string themeDir)
        {
            string[] exts = { "mp3", "flac", "ogg", "wav", "m4a" };
            foreach (string ext in exts)
            {
                string cand = Path.Combine(themeDir, "bgm." + ext);
                if (File.Exists(cand)) return cand;
            }
            return null;
        }

        private static string FindMpvExe()
        {
            string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string[] cands =
            {
                Path.Combine(localApp, "Programs", "Lively Wallpaper", "plugins", "mpv", "mpv.exe"),
                @"C:\Program Files\Lively Wallpaper\plugins\mpv\mpv.exe",
                @"C:\Program Files (x86)\Lively Wallpaper\plugins\mpv\mpv.exe"
            };
            foreach (string c in cands)
            {
                if (File.Exists(c)) return c;
            }
            return null;
        }

        private static int Clamp(int val, int min, int max)
        {
            if (val < min) return min;
            if (val > max) return max;
            return val;
        }
    }

    public static class Logger
    {
        private static string _logPath;

        public static void Init(string path)
        {
            _logPath = path;
            try
            {
                if (File.Exists(_logPath) && new FileInfo(_logPath).Length > 256 * 1024)
                    File.Delete(_logPath);
            }
            catch { }
        }

        public static void Log(string message)
        {
            if (string.IsNullOrEmpty(_logPath)) return;
            try
            {
                File.AppendAllText(_logPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff ") + message + Environment.NewLine);
            }
            catch { }
        }
    }
}
