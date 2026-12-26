using System;
using System.Diagnostics;
using System.IO;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace InkSuite {
    using Map = System.Collections.Generic.Dictionary<string, object>;
    internal sealed class Worker : IDisposable {
        readonly SemaphoreSlim gate = new SemaphoreSlim(1);
        readonly string program;
        readonly bool once;
        Process process;
        StreamWriter input;
        bool disposed;

        public Worker(string script, bool single = false) { program = script; once = single; }
        void Start() {
            string binary = Path.Combine(Store.Res, "python", "python.exe");
            if (!File.Exists(binary)) throw new UserError("缺少内置 Python，请重新安装 InkSuite。");
            var info = new ProcessStartInfo(binary, "-I -B -X utf8 -u " + program) {
                WorkingDirectory = Store.Res, UseShellExecute = false, CreateNoWindow = true,
                RedirectStandardInput = true, RedirectStandardOutput = true, RedirectStandardError = true,
                StandardOutputEncoding = Store.Utf8, StandardErrorEncoding = Store.Utf8
            };
            info.EnvironmentVariables.Remove("OPENAI_API_KEY");
            info.EnvironmentVariables.Remove("CODEX_API_KEY");
#if TEST
            info.EnvironmentVariables["LOCALAPPDATA"] = AppDomain.CurrentDomain.BaseDirectory;
#endif
            process = Process.Start(info);
            process.BeginErrorReadLine(); // do not retain document contents or provider errors in logs
            input = new StreamWriter(process.StandardInput.BaseStream, Store.Utf8) { NewLine = "\n", AutoFlush = true };
        }
        public async Task<Map> Send(object request) {
            await gate.WaitAsync();
            try {
                if (disposed) throw new ObjectDisposedException("Worker");
                if (process == null || process.HasExited) { Stop(); Start(); }
                string line = await Task.Run(() => Json.Encode(request));
                await input.WriteLineAsync(line);
                if (once) input.Close();
                var read = process.StandardOutput.ReadLineAsync();
                if (await Task.WhenAny(read, Task.Delay(once ? 180000 : 90000)) != read) {
                    Stop();
                    throw new UserError("处理超时，未自动重试。");
                }
                var raw = await read;
                if (string.IsNullOrEmpty(raw)) throw new UserError("本机处理进程已退出，请检查运行库或重新安装。");
                Map result = await Task.Run(() => Json.Parse(raw));
                if (result.Str("error") != "") throw new UserError(result.Str("error"));
                return result;
            } catch (UserError) { throw; }
            catch (Exception) {
                Stop();
                throw new UserError("无法运行内置处理程序，原稿已保留。");
            } finally {
                if (once) Stop();
                gate.Release();
            }
        }
        void Stop() {
            if (process == null) return;
            try { input.Close(); } catch {}
            try { if (!process.WaitForExit(200)) process.Kill(); } catch {}
            process.Dispose();
            input = null;
            process = null;
        }
        public void Dispose() { disposed = true; Stop(); }
    }
}
