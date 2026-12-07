using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.ServiceProcess;
using System.Text;
using System.Threading;

namespace AIWallpaperDaemon
{
    public static class SessionState
    {
        private const int WTS_CURRENT_SESSION = -1;
        private const int WTS_INFO_CLASS_SESSION_INFO_EX = 25;
        private const int WTS_SESSIONSTATE_LOCK = 0;
        private const int WTS_SESSIONSTATE_UNLOCK = 1;
        private const uint DESKTOP_READOBJECTS = 0x0001;
        private const int UOI_NAME = 2;

        [DllImport("wtsapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool WTSQuerySessionInformationW(
            IntPtr hServer,
            int sessionId,
            int wtsInfoClass,
            out IntPtr ppBuffer,
            out int pBytesReturned);

        [DllImport("wtsapi32.dll")]
        private static extern void WTSFreeMemory(IntPtr pMemory);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern IntPtr OpenInputDesktop(uint dwFlags, bool fInherit, uint dwDesiredAccess);

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool CloseDesktop(IntPtr hDesktop);

        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern bool GetUserObjectInformationW(
            IntPtr hObj,
            int nIndex,
            byte[] pvInfo,
            int nLength,
            out int lpnLengthNeeded);

        public static bool QueryWtsLockFlags(out int level, out int sessionId, out int connectState, out int sessionFlags)
        {
            level = -1;
            sessionId = -1;
            connectState = -1;
            sessionFlags = -1;
            IntPtr buf = IntPtr.Zero;
            int bytes = 0;
            try
            {
                if (!WTSQuerySessionInformationW(IntPtr.Zero, WTS_CURRENT_SESSION, WTS_INFO_CLASS_SESSION_INFO_EX, out buf, out bytes))
                    return false;
                if (buf == IntPtr.Zero || bytes < 20)
                    return false;

                // WTSINFOEXW layout on x64 has 4 bytes alignment padding after DWORD Level (offset 0)
                // because WTSINFOEX_LEVEL1_W contains LARGE_INTEGER (8-byte aligned):
                //   offset 0:  DWORD Level (1)
                //   offset 4:  4-byte padding on x64
                //   offset 8:  ULONG SessionId
                //   offset 12: WTS_CONNECTSTATE_CLASS SessionState (0 = WTSActive)
                //   offset 16: LONG SessionFlags (0 = LOCK, 1 = UNLOCK, -1 = UNKNOWN)
                level = Marshal.ReadInt32(buf, 0);
                if (level != 1) return false;

                int mySid = Process.GetCurrentProcess().SessionId;
                int baseOff = (IntPtr.Size == 8) ? 8 : 4;
                sessionId = Marshal.ReadInt32(buf, baseOff);
                connectState = Marshal.ReadInt32(buf, baseOff + 4);
                sessionFlags = Marshal.ReadInt32(buf, baseOff + 8);
                return sessionId == mySid;
            }
            catch
            {
                return false;
            }
            finally
            {
                if (buf != IntPtr.Zero) WTSFreeMemory(buf);
            }
        }

        public static string QueryInputDesktopName(out int win32Error)
        {
            win32Error = 0;
            IntPtr hDesk = OpenInputDesktop(0, false, DESKTOP_READOBJECTS);
            if (hDesk == IntPtr.Zero)
            {
                win32Error = Marshal.GetLastWin32Error();
                return null;
            }
            try
            {
                int needed = 0;
                GetUserObjectInformationW(hDesk, UOI_NAME, null, 0, out needed);
                if (needed <= 0)
                {
                    win32Error = Marshal.GetLastWin32Error();
                    return "";
                }
                byte[] buf = new byte[needed];
                if (!GetUserObjectInformationW(hDesk, UOI_NAME, buf, buf.Length, out needed))
                {
                    win32Error = Marshal.GetLastWin32Error();
                    return "";
                }
                return Encoding.Unicode.GetString(buf, 0, needed).TrimEnd('\0');
            }
            finally
            {
                CloseDesktop(hDesk);
            }
        }

        public static bool IsCurrentSessionLocked(out string detail)
        {
            int level, sid, conn, flags;
            bool wtsOk = QueryWtsLockFlags(out level, out sid, out conn, out flags);
            int deskErr;
            string desk = QueryInputDesktopName(out deskErr);

            detail = string.Format(
                "wtsOk={0} level={1} sid={2} conn={3} flags={4} desk={5} deskErr={6}",
                wtsOk, level, sid, conn, flags, desk ?? "<null>", deskErr);

            if (desk == null || !string.Equals(desk, "Default", StringComparison.OrdinalIgnoreCase))
                return true;
            if (wtsOk && flags == WTS_SESSIONSTATE_LOCK)
                return true;
            return false;
        }

        public static void WaitForAudioServiceReady(int maxWaitMs)
        {
            DateTime deadline = DateTime.UtcNow.AddMilliseconds(maxWaitMs);
            while (DateTime.UtcNow < deadline)
            {
                try
                {
                    using (var sc = new ServiceController("Audiosrv"))
                    {
                        if (sc.Status == ServiceControllerStatus.Running)
                            return;
                    }
                }
                catch
                {
                    return;
                }
                Thread.Sleep(150);
            }
        }
    }
}
