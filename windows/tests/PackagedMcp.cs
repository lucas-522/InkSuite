using System;
using System.IO;
using System.Linq;
using System.Text;
using System.Diagnostics;
using System.Threading.Tasks;
using System.Collections.Generic;

namespace InkSuite {
    using Map = Dictionary<string,object>;
    internal sealed partial class Smoke {
        static async Task<Map> Rpc(Process process, string method, object args) {
            // MCP stdio uses UTF-8 even if the parent console has a legacy Windows code page.
            var payload=Store.Utf8.GetBytes(Json.Encode(new { jsonrpc="2.0",id=1,method,@params=args })+"\n");
            await process.StandardInput.BaseStream.WriteAsync(payload,0,payload.Length);
            await process.StandardInput.BaseStream.FlushAsync();
            var read = process.StandardOutput.ReadLineAsync();
            if (await Task.WhenAny(read,Task.Delay(8000)) != read) throw new TimeoutException("MCP reply timeout");
            var response=Json.Parse(await read);
            if (response.ContainsKey("error")) throw new Exception("MCP RPC error "+Json.Encode(response["error"]));
            var result = (Map)response["result"];
            if (result.Flag("isError")) throw new Exception("MCP rejected a valid request");
            return result;
        }
        static Map[] Parts(Map data) { return Json.Decode<Map[]>(Json.Encode(data["content"])); }
        async Task PackagedMcp() {
            tutor.MockRequest=null;
            foreach (var mode in new[]{"mcp","antigravity"}) {
                var config=Json.Parse(new Providers().MCP(mode));
                var entry=(Map)((Map)config["mcpServers"])["inksuite"];
                var args=Json.Decode<string[]>(Json.Encode(entry["args"]));
                var info=new ProcessStartInfo(entry.Str("command"),String.Join(" ",args.Select(a=>"\""+a+"\""))) {
                    WorkingDirectory=output,UseShellExecute=false,CreateNoWindow=true,
                    RedirectStandardInput=true,RedirectStandardOutput=true,StandardOutputEncoding=Store.Utf8,
                    RedirectStandardError=true,StandardErrorEncoding=Store.Utf8
                };
                info.EnvironmentVariables["LOCALAPPDATA"]=output;
                using (var p=Process.Start(info)) {
                    try {
                        p.BeginErrorReadLine();
                        await Rpc(p,"initialize",new {protocolVersion="2025-11-25"});
                        await p.StandardInput.WriteLineAsync("{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}");
                        await p.StandardInput.FlushAsync();
                        var pair=Parts(await Rpc(p,"tools/call",new {name="ink_pair",arguments=new {}}));
                        var handle=Json.Parse(pair[0].Str("text"));
                        string id=handle.Str("session"),code=handle.Str("code");
                        Check(code.Length==10 && id.Length>10,"packaged "+mode+" pair");
                        await Eval(tutor, "await call('configure',{mode:'"+mode+"',pairing:'"+code+"'})");
                        Check(!Store.Read(Path.Combine(Store.Root,"settings.json")).Contains(code) && new Providers().NeedsPair,
                            mode+" pairing is memory only");
                        bool image=mode=="antigravity";
                        var send=tutor.Ask(image ? "" : "分母能等于零吗？",image);
                        var parts=Parts(await Rpc(p,"tools/call",new {name="ink_next",arguments=new {session=id}}));
                        string ticket=parts[0].Str("text").Split(' ').Last();
                        Check(image ? parts.Length==3 && parts[2].Str("type")=="image" && parts[2].Str("data").StartsWith("iVBOR")
                            : parts.Length==2 && parts[1].Str("text").Contains("分母能等于零吗？"),"packaged "+mode+" receives one requested payload");
                        await Rpc(p,"tools/call",new {name="ink_reply",arguments=new {session=id,ticket,reply="先考虑定义域。"}});
                        Check((await send).Contains("新回复") && Store.Read(Path.Combine(Store.Tutor,"notes.json")).Contains("先考虑定义域"),
                            "packaged "+mode+" reply through UI worker");
                        await Rpc(p,"tools/call",new { name="ink_stop",arguments=new {session=id}});
                        bool blocked=false;
                        try { await tutor.Ask("应拒绝",false); } catch (UserError) { blocked=true; }
                        Check(blocked,"disconnected "+mode+" does not queue or forward");
                        await Eval(tutor,"await call('configure',{mode:'local'})");
                    } finally {
                        p.StandardInput.Close();
                        if (!p.WaitForExit(2500)) p.Kill();
                    }
                }
            }
        }
    }
}
