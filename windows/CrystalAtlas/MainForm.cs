using System;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Windows.Forms;
using Microsoft.Web.WebView2.Core;
using Microsoft.Web.WebView2.WinForms;

namespace CrystalAtlas
{
    internal sealed class MainForm : Form
    {
        private readonly WebView2 _webView;

        public MainForm()
        {
            Text = "晶体单形 3D 图鉴";
            StartPosition = FormStartPosition.CenterScreen;
            ClientSize = new Size(1280, 800);
            MinimumSize = new Size(820, 560);

            try
            {
                Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch
            {
            }

            _webView = new WebView2
            {
                Dock = DockStyle.Fill
            };
            Controls.Add(_webView);
            Load += OnLoad;
        }

        private async void OnLoad(object sender, EventArgs e)
        {
            try
            {
                string www = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "www");
                string entry = Path.Combine(www, "index.html");
                if (!File.Exists(entry))
                {
                    throw new FileNotFoundException("应用内容缺失：www\\index.html", entry);
                }

                string userDataFolder = Path.Combine(
                    Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "ZBo.CrystalAtlas",
                    "WebView2");
                Directory.CreateDirectory(userDataFolder);

                CoreWebView2Environment environment =
                    await CoreWebView2Environment.CreateAsync(null, userDataFolder);
                await _webView.EnsureCoreWebView2Async(environment);

                CoreWebView2 core = _webView.CoreWebView2;
                core.Settings.AreDevToolsEnabled = false;
                core.Settings.AreDefaultContextMenusEnabled = false;
                core.Settings.IsStatusBarEnabled = false;
                core.Settings.IsZoomControlEnabled = true;
                core.NewWindowRequested += OnNewWindowRequested;

                core.SetVirtualHostNameToFolderMapping(
                    "crystal.local",
                    www,
                    CoreWebView2HostResourceAccessKind.Allow);

                // 加一次性查询串，避免 WebView2 的 HTTP 缓存命中旧版 index.html。
                core.Navigate("https://crystal.local/index.html?v=" + DateTime.UtcNow.Ticks);
            }
            catch (Exception ex)
            {
                if (IsDisposed || Disposing)
                {
                    return;
                }

                MessageBox.Show(
                    this,
                    "无法启动应用内置的浏览器组件。\r\n\r\n" +
                    "请确认系统已安装 Microsoft Edge WebView2 Runtime。\r\n" +
                    "Windows 10/11 通常已自带；如缺失，可从微软官网下载安装。\r\n\r\n" +
                    "详细信息：" + ex.Message,
                    "晶体单形 3D 图鉴",
                    MessageBoxButtons.OK,
                    MessageBoxIcon.Error);
                Close();
            }
        }

        private static void OnNewWindowRequested(object sender, CoreWebView2NewWindowRequestedEventArgs e)
        {
            e.Handled = true;
            try
            {
                Process.Start(new ProcessStartInfo(e.Uri)
                {
                    UseShellExecute = true
                });
            }
            catch
            {
            }
        }
    }
}
