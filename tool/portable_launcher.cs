using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Windows.Forms;

internal static class Program
{
    [STAThread]
    private static int Main()
    {
        try
        {
            string exeDir = AppDomain.CurrentDomain.BaseDirectory;
            string runtime = ChooseRuntime(exeDir);
            string marker = Path.Combine(runtime, "payload.ok");
            byte[] payloadBytes = ReadPayload();
            string payloadHash = Sha256(payloadBytes);
            string installedHash = File.Exists(marker) ? File.ReadAllText(marker).Trim() : "";
            if (!string.Equals(installedHash, payloadHash, StringComparison.OrdinalIgnoreCase))
            {
                if (Directory.Exists(runtime))
                {
                    Directory.Delete(runtime, true);
                }
                Directory.CreateDirectory(runtime);
                using (var zipStream = new MemoryStream(payloadBytes))
                using (var zip = new ZipArchive(zipStream, ZipArchiveMode.Read))
                {
                    zip.ExtractToDirectory(runtime);
                }
                File.WriteAllText(marker, payloadHash);
            }

            string dataDir = ChooseData(exeDir);
            Directory.CreateDirectory(dataDir);
            var start = new ProcessStartInfo
            {
                FileName = Path.Combine(runtime, "BetaTwoApp.exe"),
                WorkingDirectory = runtime,
                UseShellExecute = false,
            };
            start.EnvironmentVariables["BETA_TWO_DATA"] = dataDir;
            start.EnvironmentVariables["BETA_TWO_EXE"] = Path.Combine(exeDir, "BetaTwo.exe");
            Process.Start(start);
            return 0;
        }
        catch (Exception ex)
        {
            MessageBox.Show("Beta Two could not start.\n" + ex.Message, "Beta Two");
            return 1;
        }
    }

    private static byte[] ReadPayload()
    {
        using (Stream payload = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
        {
            if (payload == null)
            {
                throw new InvalidOperationException("Beta Two package is missing.");
            }
            using (var copy = new MemoryStream())
            {
                payload.CopyTo(copy);
                return copy.ToArray();
            }
        }
    }

    private static string Sha256(byte[] bytes)
    {
        using (var sha = SHA256.Create())
        {
            return BitConverter.ToString(sha.ComputeHash(bytes)).Replace("-", "").ToLowerInvariant();
        }
    }

    private static string ChooseRuntime(string exeDir)
    {
        string beside = Path.Combine(exeDir, "BetaTwo-runtime");
        if (CanWrite(exeDir))
        {
            return beside;
        }
        string local = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        return Path.Combine(local, "BetaTwo", "runtime");
    }

    private static string ChooseData(string exeDir)
    {
        string beside = Path.Combine(exeDir, "BetaTwoData");
        if (CanWrite(exeDir))
        {
            return beside;
        }
        string appData = Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData);
        return Path.Combine(appData, "BetaTwo");
    }

    private static bool CanWrite(string dir)
    {
        try
        {
            string probe = Path.Combine(dir, ".beta-two-write");
            File.WriteAllText(probe, "ok");
            File.Delete(probe);
            return true;
        }
        catch
        {
            return false;
        }
    }
}
