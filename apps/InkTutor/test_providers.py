"""Offline provider and end-to-end stdio/Unix socket checks. Only synthetic data."""
import base64
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

import ai_worker as worker
import ink_mcp

PICTURE = base64.b64encode(b"\x89PNG\r\n\x1a\nsynthetic").decode()
ANSWER = {"choices":[{"message":{"role":"assistant","content":"[纠错] check x\n[进展] step",
                                "reasoning_content":"internal"},"finish_reason":"stop"}]}


class Requests(unittest.TestCase):
    def setUp(self):
        td = tempfile.TemporaryDirectory()
        self.addCleanup(td.cleanup)
        self.dir = Path(td.name)
        for p in [patch.object(worker,"p",self.dir),patch.object(worker.subprocess,"run",side_effect=AssertionError)]:
            p.start()
            self.addCleanup(p.stop)
        transport = patch.object(worker.http.client,"HTTPSConnection")
        self.http = transport.start()
        self.addCleanup(transport.stop)
        self.conn = self.http.return_value
        self.response = self.conn.getresponse.return_value
        self.response.status = 200
        self.response.read.return_value = json.dumps(ANSWER).encode()

    def send(self, mode, **kw):
        return worker.handle(dict({"mode":mode,"key":"demo-"+mode,"model":"demo","png":PICTURE},**kw))

    def test_endpoints_image_and_lesson(self):
        for mode, host, path in [
            ("gemini","generativelanguage.googleapis.com","/v1beta/openai/chat/completions"),
            ("deepseek","api.deepseek.com","/chat/completions")]:
            self.http.reset_mock()
            outcome = self.send(mode,lesson={"title":"demo"})
            self.assertEqual(outcome,{"ok":True,"correction":True,"step":"step"})
            self.http.assert_called_once_with(host,timeout=90)
            method,actual,body,headers = self.conn.request.call_args.args
            self.assertEqual((method,actual),("POST",path))
            self.assertEqual(headers["Authorization"],"Bearer demo-"+mode)
            self.assertNotIn(b"demo-"+mode.encode(),body)
            content = json.loads(body)["messages"][0]["content"]
            self.assertIn("demo",content[0]["text"])
            self.assertEqual(content[1]["image_url"]["url"],"data:image/png;base64,"+PICTURE)
        notes = (self.dir/"notes.json").read_text()
        for term in ("internal","demo-gemini","demo-deepseek",PICTURE):
            self.assertNotIn(term,notes)
        self.assertIn("DeepSeek",notes)
        self.assertIn("Gemini",notes)

    def test_plain_text_and_quiet_auto(self):
        self.response.read.return_value = json.dumps({"choices":[{"finish_reason":"stop","message":{
            "role":"assistant","content":"看过了，继续。"}}]}).encode()
        self.assertEqual(self.send("deepseek",automatic=True),{"quiet":True})
        self.assertFalse((self.dir/"notes.json").exists())
        self.assertEqual(self.send("gemini",png="",text="abc"),{"ok":True})
        parts=json.loads(self.conn.request.call_args.args[2])["messages"][0]["content"]
        self.assertEqual([p["type"] for p in parts],["text"])
        self.assertNotIn(worker.MEMORY,parts[0]["text"])

    def test_invalid_routes_keys_and_models(self):
        for mode, item in [("desktop",{}),("custom",{}),("api",{"model":"sk-test"}),
                           ("gemini",{"key":"sk-example"}),("api",{"key":"AIzaexample"}),
                           ("deepseek",{"key":"sk-proj-example"}),("gemini",{"model":"AIzaExample"})]:
            self.assertIn("error",self.send(mode,**item))
        self.http.assert_not_called()

    def test_no_retry_redirect_or_fallback(self):
        for mode in ("gemini","deepseek"):
            for status in (301,307,401,403,429,500):
                self.http.reset_mock()
                self.response.status=status
                self.assertIn("error",self.send(mode))
                self.assertEqual(self.http.call_count,1)
                self.assertEqual(self.conn.request.call_count,1)
            self.response.status=200
            self.response.read.return_value=b'{"choices": []}'
            self.assertIn("error",self.send(mode))
        self.assertFalse((self.dir/"notes.json").exists())


class MCP(unittest.TestCase):
    def setUp(self):
        self.temp=tempfile.TemporaryDirectory(dir="/private/tmp" if sys.platform=="darwin" else None)
        self.addCleanup(self.temp.cleanup)
        self.home=Path(self.temp.name)
        self.env={"HOME":self.temp.name,"LANG":"en_US.UTF-8","PATH":"/usr/bin:/bin"}
        if os.name == "nt":
            self.env.update(LOCALAPPDATA=self.temp.name, USERPROFILE=self.temp.name, SystemRoot=os.environ["SystemRoot"])
        resources=Path(os.environ.get("INK_TEST_RESOURCES",Path(__file__).resolve().parent)).resolve()
        self.python=str(resources/"python/bin/python3.13") if "INK_TEST_RESOURCES" in os.environ else sys.executable
        self.base=[self.python,"-I","-B","-X","utf8"]
        self.worker=self.base+[str(resources/"ai_worker.py")]
        self.server=self.base+[str(resources/"ink_mcp.py")]
        self.request={"mode":"antigravity","png":PICTURE,"key":"never-visible","lesson":{"title":"Synthetic"}}
        self.processes=[]

    def start(self, client="antigravity"):
        self.agent=subprocess.Popen(self.server+[client],env=self.env,stdin=subprocess.PIPE,stdout=subprocess.PIPE)
        self.processes.append(self.agent)
        self.assertIn("error",self.rpc("tools/list"))
        self.assertIn("tools",self.rpc("initialize",protocolVersion="2025-06-18")["result"]["capabilities"])
        self.agent.stdin.write(b'{"jsonrpc":"2.0","method":"notifications/initialized"}\n')
        self.assertEqual({x["name"] for x in self.rpc("tools/list")["result"]["tools"]},
                         {"ink_pair","ink_next","ink_reply","ink_stop"})
        pair=json.loads(self.call("ink_pair")["content"][0]["text"])
        self.sid=pair["session"]
        self.request.update(mode=client,pairing=pair["code"])

    def tearDown(self):
        for p in self.processes:
            if not p.stdin.closed:
                p.stdin.close()
            try:
                p.wait(timeout=3)
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()
            p.stdout.close()

    def rpc(self, method, **params):
        import select
        self.agent.stdin.write((json.dumps({"jsonrpc":"2.0","id":1,"method":method,"params":params})+"\n").encode())
        self.agent.stdin.flush()
        if os.name == "nt":
            import _winapi, msvcrt, time
            handle=msvcrt.get_osfhandle(self.agent.stdout.fileno())
            deadline=time.monotonic()+6
            while not _winapi.PeekNamedPipe(handle,0)[0]:
                if time.monotonic()>deadline: self.fail("MCP response timeout")
                time.sleep(.01)
        else:
            self.assertTrue(select.select([self.agent.stdout],[],[],6)[0],"MCP response timeout")
        return json.loads(self.agent.stdout.readline())

    def call(self,name,**args):
        return self.rpc("tools/call",name=name,arguments=args)["result"]

    def invoke(self, **overrides):
        req=dict(self.request,**overrides)
        proc=subprocess.Popen(self.worker,stdin=subprocess.PIPE,stdout=subprocess.PIPE,env=self.env)
        self.processes.append(proc)
        proc.stdin.write(json.dumps(req).encode())
        proc.stdin.close()
        return proc

    def result(self,proc):
        self.assertEqual(proc.wait(timeout=5),0)
        return json.loads(proc.stdout.read())

    def test_both_clients_pair_request_reply_and_replay(self):
        for client in ("antigravity","mcp"):
            self.start(client)
            self.assertTrue(self.call("ink_next",session="other")["isError"])
            self.assertTrue(self.call("ink_next",session=self.sid,path="any")["isError"])
            job=self.invoke()
            parts=self.call("ink_next",session=self.sid)["content"]
            self.assertNotIn("never-visible",str(parts))
            self.assertIn("Synthetic",parts[1]["text"])
            self.assertEqual(parts[2],dict(type="image",mimeType="image/png",data=PICTURE))
            token=parts[0]["text"].split()[-1]
            self.assertTrue(self.call("ink_reply",session=self.sid,ticket="wrong",reply="x")["isError"])
            args=dict(session=self.sid,ticket=token,reply="[纠错] new reply\n[进展] OK")
            self.assertNotIn("isError",self.call("ink_reply",**args))
            self.assertTrue(self.call("ink_reply",**args)["isError"])
            self.assertEqual(self.result(job),{"ok":True,"correction":True,"step":"OK"})
            self.call("ink_stop",session=self.sid)
            self.assertIn("error",self.result(self.invoke()))
        self.assertFalse(list(self.home.rglob("*.sock")))
        self.assertFalse(list(self.home.rglob("*.png")))
        history=next(self.home.rglob("notes.json")).read_text()
        self.assertNotIn(PICTURE,history)
        self.assertIn("new reply",history)

    def test_cross_provider_cancel_and_rotation(self):
        self.start()
        self.assertIn("error",self.result(self.invoke(mode="mcp")))
        job=self.invoke(png="",text="question")
        self.assertEqual(len(self.call("ink_next",session=self.sid)["content"]),2)
        self.call("ink_pair")
        self.assertTrue(self.call("ink_next",session=self.sid)["isError"])
        self.assertIn("error",self.result(job))
        self.assertFalse(list(self.home.rglob("notes.json")))

    def test_reject_paths_and_unsafe_directory(self):
        with patch.object(ink_mcp.Path,"home",return_value=self.home):
            for value in ("../", "", "a"*11):
                with self.assertRaises(ValueError):
                    ink_mcp.endpoint("mcp",value)
            path=ink_mcp.endpoint("mcp","a"*10)
            if os.name == "nt":
                self.assertTrue(path.startswith("\\\\.\\pipe\\InkSuite-S-1-"))
                self.assertNotEqual(path, ink_mcp.endpoint("antigravity","a"*10))
                return
            path.parent.chmod(0o755)
            with self.assertRaises(ValueError):
                ink_mcp.endpoint("mcp","a"*10)


if __name__=="__main__":
    unittest.main()
