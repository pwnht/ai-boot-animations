using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.IO.Pipes;
using System.Text;
using System.Threading;

namespace AIWallpaperDaemon
{
    public sealed class MpvController : IDisposable
    {
        private readonly object _gate = new object();
        private Process _proc;
        private string _pipeName;
        private bool _isPlaying;
        private readonly Action _onPlaybackEnded;

        public MpvController(Action onPlaybackEnded)
        {
            _onPlaybackEnded = onPlaybackEnded;
        }

        public bool IsRunning
        {
            get
            {
                lock (_gate)
                {
                    return _proc != null && !_proc.HasExited;
                }
            }
        }

        public bool IsPlaying
        {
            get
            {
                lock (_gate)
                {
                    return _proc != null && !_proc.HasExited && _isPlaying;
                }
            }
        }

        public void PreStage(IntroConfig cfg, IntPtr hostHwnd)
        {
            Cancel();
            if (!CanLaunch(cfg) || hostHwnd == IntPtr.Zero) return;

            string pipe = "aiwp-intro-" + Guid.NewGuid().ToString("N").Substring(0, 8);
            string args = BuildArgs(cfg, hostHwnd, pipe, true);
            StartMpvProcess(cfg.MpvExePath, args, pipe, false);
            Logger.Log("PreStaged embedded mpv (wid=" + hostHwnd.ToInt64() + ") theme=" + cfg.LockTheme + " pipe=" + pipe);
        }

        public bool ResumeOrStart(IntroConfig cfg, IntPtr hostHwnd)
        {
            if (!CanLaunch(cfg) || hostHwnd == IntPtr.Zero) return false;

            string pipe;
            bool stagedAlive;
            lock (_gate)
            {
                stagedAlive = (_proc != null && !_proc.HasExited && !_isPlaying && !string.IsNullOrEmpty(_pipeName));
                pipe = _pipeName;
            }

            if (stagedAlive)
            {
                bool resumed = SendUnpauseAndUnmute(pipe);
                if (resumed)
                {
                    lock (_gate) { _isPlaying = true; }
                    Logger.Log("Resumed pre-staged embedded mpv via pipe=" + pipe);
                    return true;
                }
                Logger.Log("Pre-staged pipe failed; falling back to fresh embedded mpv launch.");
            }

            Cancel();
            string freshPipe = "aiwp-intro-" + Guid.NewGuid().ToString("N").Substring(0, 8);
            string args = BuildArgs(cfg, hostHwnd, freshPipe, false);
            StartMpvProcess(cfg.MpvExePath, args, freshPipe, true);
            Logger.Log("Started fresh embedded mpv (wid=" + hostHwnd.ToInt64() + ") theme=" + cfg.LockTheme);
            return true;
        }

        public void Cancel()
        {
            Process toKill;
            lock (_gate)
            {
                toKill = _proc;
                _proc = null;
                _pipeName = null;
                _isPlaying = false;
            }
            if (toKill != null)
            {
                try
                {
                    if (!toKill.HasExited) toKill.Kill();
                }
                catch { }
                try { toKill.Dispose(); } catch { }
            }
        }

        private bool CanLaunch(IntroConfig cfg)
        {
            if (cfg == null) return false;
            if (string.IsNullOrEmpty(cfg.MpvExePath) || !File.Exists(cfg.MpvExePath))
            {
                Logger.Log("mpv.exe missing");
                return false;
            }
            if (string.IsNullOrEmpty(cfg.IntroVideoPath) || !File.Exists(cfg.IntroVideoPath))
            {
                Logger.Log("intro.mp4 missing: " + cfg.IntroVideoPath);
                return false;
            }
            return true;
        }

        private void StartMpvProcess(string mpvExe, string args, string pipeName, bool playing)
        {
            var psi = new ProcessStartInfo
            {
                FileName = mpvExe,
                Arguments = args,
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden
            };
            var p = new Process { StartInfo = psi, EnableRaisingEvents = true };
            p.Exited += (s, e) =>
            {
                bool wasCurrent = false;
                lock (_gate)
                {
                    if (object.ReferenceEquals(_proc, p))
                    {
                        wasCurrent = _isPlaying;
                        _proc = null;
                        _pipeName = null;
                        _isPlaying = false;
                    }
                }
                try { p.Dispose(); } catch { }
                if (wasCurrent && _onPlaybackEnded != null)
                {
                    _onPlaybackEnded();
                }
            };
            p.Start();
            lock (_gate)
            {
                _proc = p;
                _pipeName = pipeName;
                _isPlaying = playing;
            }
        }

        private bool SendUnpauseAndUnmute(string pipeName)
        {
            for (int attempt = 0; attempt < 25; attempt++)
            {
                try
                {
                    using (var client = new NamedPipeClientStream(".", pipeName, PipeDirection.InOut))
                    {
                        client.Connect(120);
                        using (var writer = new StreamWriter(client, new UTF8Encoding(false)) { AutoFlush = true })
                        {
                            writer.WriteLine("{\"command\":[\"set_property\",\"mute\",false]}");
                            writer.WriteLine("{\"command\":[\"set_property\",\"pause\",false]}");
                        }
                        return true;
                    }
                }
                catch
                {
                    if (!IsRunning) return false;
                    Thread.Sleep(40);
                }
            }
            return false;
        }

        private static string BuildArgs(IntroConfig cfg, IntPtr hostHwnd, string pipeName, bool paused)
        {
            // Embed inside WS_EX_TOOLWINDOW curtain via --wid + non-flip D3D11 (no --fs):
            // prevents NVIDIA App / ShadowPlay from hooking mpv as a 3D game (OSC=0, GAME=0, DLSS=0).
            var list = new List<string>
            {
                "--no-config",
                "--no-terminal",
                "--no-input-default-bindings",
                "--input-conf=" + cfg.InputConfPath,
                "--no-osc",
                "--no-osd-bar",
                "--really-quiet",
                "--cursor-autohide=always",
                "--panscan=1.0",
                "--keep-open=no",
                "--title=AIWallpaperIntro",
                "--wid=" + hostHwnd.ToInt64(),
                "--vo=gpu",
                "--gpu-api=d3d11",
                "--d3d11-flip=no",
                "--hwdec=auto-safe",
                "--volume=" + cfg.IntroVolume,
                @"--input-ipc-server=\\.\pipe\" + pipeName
            };

            if (paused)
            {
                list.Add("--pause");
                list.Add("--mute=yes");
            }

            if (cfg.BgmEnabled && cfg.BgmVolume > 0 && !string.IsNullOrEmpty(cfg.BgmPath) && File.Exists(cfg.BgmPath))
            {
                string gain = (cfg.BgmVolume / 100.0).ToString("0.000", CultureInfo.InvariantCulture);
                string lavfi =
                    "[aid1]aresample=48000,aformat=channel_layouts=stereo,asplit[voice_out][voice_sc];" +
                    "[aid2]aresample=48000,aformat=channel_layouts=stereo,volume=" + gain + "[bgm_lvl];" +
                    "[bgm_lvl][voice_sc]sidechaincompress=threshold=0.04:ratio=3:attack=30:release=400[bgm_duck];" +
                    "[voice_out][bgm_duck]amix=inputs=2:duration=first:dropout_transition=2:normalize=0[ao]";
                list.Add("--audio-file=" + cfg.BgmPath);
                list.Add("--lavfi-complex=" + lavfi);
            }

            list.Add(cfg.IntroVideoPath);

            var sb = new StringBuilder();
            for (int i = 0; i < list.Count; i++)
            {
                if (i > 0) sb.Append(' ');
                string a = list[i];
                if (a.IndexOfAny(new[] { ' ', '\t', ';', '"' }) >= 0)
                    sb.Append('"').Append(a.Replace("\"", "\\\"")).Append('"');
                else
                    sb.Append(a);
            }
            return sb.ToString();
        }

        public void Dispose()
        {
            Cancel();
        }
    }
}
