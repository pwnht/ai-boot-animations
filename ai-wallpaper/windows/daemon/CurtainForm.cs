using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace AIWallpaperDaemon
{
    public sealed class CurtainForm : Form
    {
        private static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);
        private const uint SWP_NOACTIVATE = 0x0010;
        private const uint SWP_SHOWWINDOW = 0x0040;
        private const int WS_EX_TOOLWINDOW = 0x00000080;
        private const int WS_EX_TOPMOST = 0x00000008;

        [DllImport("user32.dll", SetLastError = true)]
        private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

        [DllImport("user32.dll")]
        private static extern bool SetForegroundWindow(IntPtr hWnd);

        private readonly Action _onUserDismiss;
        private readonly Panel _videoHost;

        public IntPtr VideoHostHandle
        {
            get
            {
                if (!IsHandleCreated) CreateHandle();
                return _videoHost.Handle;
            }
        }

        public CurtainForm(Action onUserDismiss)
        {
            _onUserDismiss = onUserDismiss;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            ShowInTaskbar = false;
            TopMost = true;
            BackColor = Color.Black;
            DoubleBuffered = true;
            KeyPreview = true;
            Bounds = SystemInformation.VirtualScreen;

            // Embed mpv on primary monitor panel; CurtainForm black background covers any secondary monitors seamlessly
            _videoHost = new Panel
            {
                BackColor = Color.Black,
                Bounds = GetPrimaryRelativeBounds()
            };
            Controls.Add(_videoHost);

            KeyDown += OnDismissKey;
            MouseDown += (s, e) => TriggerDismiss();
            _videoHost.MouseDown += (s, e) => TriggerDismiss();
        }

        private Rectangle GetPrimaryRelativeBounds()
        {
            Rectangle virt = SystemInformation.VirtualScreen;
            Rectangle pri = Screen.PrimaryScreen.Bounds;
            return new Rectangle(pri.X - virt.X, pri.Y - virt.Y, pri.Width, pri.Height);
        }

        private void OnDismissKey(object sender, KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Escape || e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter || e.KeyCode == Keys.Q)
            {
                TriggerDismiss();
            }
        }

        private void TriggerDismiss()
        {
            if (_onUserDismiss != null) _onUserDismiss();
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ExStyle |= WS_EX_TOOLWINDOW | WS_EX_TOPMOST;
                return cp;
            }
        }

        protected override bool ShowWithoutActivation
        {
            get { return true; }
        }

        public void ShowCover(bool activate)
        {
            Bounds = SystemInformation.VirtualScreen;
            _videoHost.Bounds = GetPrimaryRelativeBounds();
            if (!Visible) Show();
            uint flags = SWP_SHOWWINDOW | (activate ? 0u : SWP_NOACTIVATE);
            SetWindowPos(Handle, HWND_TOPMOST, Bounds.X, Bounds.Y, Bounds.Width, Bounds.Height, flags);
            if (activate)
            {
                SetForegroundWindow(Handle);
                Focus();
            }
        }

        public void HideCover()
        {
            if (Visible) Hide();
        }

        public void ReassertTopMost()
        {
            if (Visible && IsHandleCreated)
            {
                const uint SWP_NOSIZE = 0x0001;
                const uint SWP_NOMOVE = 0x0002;
                SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
            }
        }
    }
}
