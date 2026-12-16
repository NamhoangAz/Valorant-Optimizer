// launcher/Launcher.cs
// "Valorant Optimizer.exe" - app 1 click cho Windows (build bang csc.exe cua .NET Framework 4.x).
//   - Chay tu thu muc du an (co web\start-web.ps1 ben canh): copy cuc bo sang %LOCALAPPDATA%\ValorantOptimizer.
//   - Chay le (moi tai tu GitHub): tai main.zip cua repo, giai nen vao %LOCALAPPDATA%\ValorantOptimizer.
//   - Tao shortcut Desktop + Start Menu (icon assets\app.ico).
//   - Server dang chay san (do cong 8686-8695): chi mo trinh duyet, KHONG hoi UAC.
//   - Chua chay: chay web\start-web.ps1 voi UAC (runas).
//   - --install-only: chi cai dat + tao shortcut, khong mo app (dung cho test tu dong).
//   - --no-browser: khong mo trinh duyet / khong elevate; exit 0 neu server dang chay, 2 neu khong.

using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Net.Sockets;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

[assembly: AssemblyTitle("Valorant Optimizer")]
[assembly: AssemblyDescription("Valorant Optimizer - Web Control Panel")]
[assembly: AssemblyProduct("Valorant Optimizer")]
[assembly: AssemblyCompany("NamhoangAz")]
[assembly: AssemblyCopyright("MIT License")]
[assembly: AssemblyVersion("1.2.0.0")]
[assembly: AssemblyFileVersion("1.2.0.0")]

static class Program
{
    private const string AppName = "Valorant Optimizer";
    private const string ZipUrl = "https://github.com/NamhoangAz/Valorant-Optimizer/archive/refs/heads/main.zip";

    [STAThread]
    private static int Main(string[] args)
    {
        bool installOnly = false;
        bool noBrowser = false;
        for (int i = 0; i < args.Length; i++)
        {
            if (string.Equals(args[i], "--install-only", StringComparison.OrdinalIgnoreCase)) installOnly = true;
            if (string.Equals(args[i], "--no-browser", StringComparison.OrdinalIgnoreCase)) noBrowser = true;
        }

        try
        {
            string exePath = Assembly.GetExecutingAssembly().Location;
            string exeDir = Path.GetDirectoryName(exePath);
            string localApp = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            string installDir = Path.Combine(localApp, "ValorantOptimizer");
            string installedExe = Path.Combine(installDir, AppName + ".exe");
            string startWeb = Path.Combine(installDir, @"web\start-web.ps1");

            if (NeedsInstall(exePath, installedExe, startWeb))
            {
                Install(exePath, exeDir, installDir, installedExe, startWeb);
            }

            EnsureShortcuts(installedExe, installDir);

            if (installOnly) return 0;

            // Server da chay san -> chi mo tab, khong can UAC.
            int runningPort = FindRunningServer(8686, 10);
            if (runningPort > 0)
            {
                if (!noBrowser) Process.Start("http://localhost:" + runningPort + "/");
                return 0;
            }
            if (noBrowser) return 2;

            Launch(startWeb, installDir);
            return 0;
        }
        catch (System.ComponentModel.Win32Exception w32)
        {
            if (w32.NativeErrorCode == 1223)
            {
                MessageBox.Show("B\u1ea1n \u0111\u00e3 hu\u1ef7 y\u00eau c\u1ea7u quy\u1ec1n Administrator.\n\u1ee8ng d\u1ee5ng c\u1ea7n quy\u1ec1n n\u00e0y \u0111\u1ec3 t\u1ed1i \u01b0u registry v\u00e0 d\u1ecbch v\u1ee5.", AppName, MessageBoxButtons.OK, MessageBoxIcon.Information);
                return 0;
            }
            Fail(w32);
            return 1;
        }
        catch (Exception ex)
        {
            Fail(ex);
            return 1;
        }
    }

    private static void Fail(Exception ex)
    {
        MessageBox.Show("Kh\u00f4ng th\u1ec3 kh\u1edfi \u0111\u1ed9ng " + AppName + ":\n\n" + ex.Message, AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
    }

    private static bool SamePath(string a, string b)
    {
        try
        {
            return string.Equals(Path.GetFullPath(a).TrimEnd('\\'), Path.GetFullPath(b).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase);
        }
        catch { return false; }
    }

    private static bool NeedsInstall(string exePath, string installedExe, string startWeb)
    {
        if (!File.Exists(installedExe) || !File.Exists(startWeb)) return true;
        try
        {
            Version mine = Assembly.GetExecutingAssembly().GetName().Version;
            Version theirs = AssemblyName.GetAssemblyName(installedExe).Version;
            return mine.CompareTo(theirs) > 0;
        }
        catch { return true; }
    }

    private static void Install(string exePath, string exeDir, string installDir, string installedExe, string startWeb)
    {
        Directory.CreateDirectory(installDir);

        string localStart = Path.Combine(exeDir, @"web\start-web.ps1");
        if (File.Exists(localStart) && !SamePath(exeDir, installDir))
        {
            // Thu muc du an (zip/checkout) nam ngay canh exe -> copy cuc bo, khong can mang.
            CopyTree(exeDir, installDir, true);
        }
        else if (!File.Exists(localStart))
        {
            // Exe chay le (Downloads) -> tai repo zip tu GitHub.
            string work = Path.Combine(Path.GetTempPath(), "vo-bootstrap-" + Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(work);
            try
            {
                string zipPath = Path.Combine(work, "main.zip");
                ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
                using (WebClient wc = new WebClient())
                {
                    wc.Headers.Add("User-Agent", "ValorantOptimizer");
                    wc.DownloadFile(ZipUrl, zipPath);
                }
                string extractDir = Path.Combine(work, "x");
                ZipFile.ExtractToDirectory(zipPath, extractDir);
                string root = FindProjectRoot(extractDir);
                if (root == null) throw new InvalidDataException("Kh\u00f4ng t\u00ecm th\u1ea5y web\\start-web.ps1 trong g\u00f3i t\u1ea3i v\u1ec1.");
                CopyTree(root, installDir, true);
            }
            finally
            {
                try { Directory.Delete(work, true); } catch { }
            }
        }

        if (!SamePath(exePath, installedExe))
        {
            File.Copy(exePath, installedExe, true);
        }

        if (!File.Exists(startWeb))
            throw new FileNotFoundException("Thi\u1ebfu web\\start-web.ps1 sau khi c\u00e0i \u0111\u1eb7t.", startWeb);
    }

    private static string FindProjectRoot(string dir)
    {
        if (File.Exists(Path.Combine(dir, @"web\start-web.ps1"))) return dir;
        foreach (string sub in Directory.GetDirectories(dir))
        {
            string r = FindProjectRoot(sub);
            if (r != null) return r;
        }
        return null;
    }

    private static void CopyTree(string src, string dst, bool top)
    {
        Directory.CreateDirectory(dst);
        foreach (string file in Directory.GetFiles(src))
        {
            File.Copy(file, Path.Combine(dst, Path.GetFileName(file)), true);
        }
        foreach (string dir in Directory.GetDirectories(src))
        {
            string name = Path.GetFileName(dir);
            if (string.Equals(name, ".git", StringComparison.OrdinalIgnoreCase)) continue;
            if (top && (string.Equals(name, "logs", StringComparison.OrdinalIgnoreCase)
                     || string.Equals(name, "backup", StringComparison.OrdinalIgnoreCase)
                     || string.Equals(name, "test_install", StringComparison.OrdinalIgnoreCase))) continue;
            if (string.Equals(name, "jobs", StringComparison.OrdinalIgnoreCase)
                && string.Equals(Path.GetFileName(src), "web", StringComparison.OrdinalIgnoreCase)) continue;
            CopyTree(dir, Path.Combine(dst, name), false);
        }
    }

    private static void EnsureShortcuts(string installedExe, string installDir)
    {
        string icon = Path.Combine(installDir, @"assets\app.ico");
        string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
        CreateShortcut(Path.Combine(desktop, AppName + ".lnk"), installedExe, installDir, icon);
        try
        {
            string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
            CreateShortcut(Path.Combine(programs, AppName + ".lnk"), installedExe, installDir, icon);
        }
        catch { }
    }

    private static void CreateShortcut(string lnkPath, string target, string workDir, string iconPath)
    {
        Type shellType = Type.GetTypeFromProgID("WScript.Shell");
        object shell = Activator.CreateInstance(shellType);
        object sc = null;
        try
        {
            sc = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
            Type scType = sc.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { target });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { workDir });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { "Valorant Optimizer - Web Control Panel" });
            if (File.Exists(iconPath))
                scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { iconPath + ",0" });
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, null);
        }
        finally
        {
            if (sc != null) Marshal.ReleaseComObject(sc);
            Marshal.ReleaseComObject(shell);
        }
    }

    private static int FindRunningServer(int basePort, int span)
    {
        for (int port = basePort; port < basePort + span; port++)
        {
            try
            {
                using (TcpClient client = new TcpClient())
                {
                    IAsyncResult ar = client.BeginConnect("127.0.0.1", port, null, null);
                    if (!ar.AsyncWaitHandle.WaitOne(150)) continue;
                    client.EndConnect(ar);
                }

                HttpWebRequest req = (HttpWebRequest)WebRequest.Create("http://localhost:" + port + "/");
                req.Timeout = 1500;
                req.ReadWriteTimeout = 1500;
                // Proxy=null: bo qua WinINet autodetect proxy (co the cham 5-10s voi localhost).
                req.Proxy = null;
                using (WebResponse resp = req.GetResponse())
                using (StreamReader sr = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
                {
                    string body = sr.ReadToEnd();
                    if (body.IndexOf("<title>Valorant Optimize", StringComparison.Ordinal) >= 0) return port;
                }
            }
            catch { }
        }
        return 0;
    }

    private static void Launch(string startWeb, string installDir)
    {
        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = "powershell.exe";
        psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -File \"" + startWeb + "\"";
        psi.UseShellExecute = true;
        psi.Verb = "runas";
        psi.WindowStyle = ProcessWindowStyle.Normal;
        psi.WorkingDirectory = installDir;
        Process.Start(psi);
    }
}