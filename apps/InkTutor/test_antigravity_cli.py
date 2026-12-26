"""Simulate the signed CLI and all model traffic; never invoke a real assistant."""
import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import ai_worker as worker
import antigravity_cli as agy

PIC = b"\x89PNG\r\n\x1a\nsynthetic"
TEXT = {"mode": "agy", "text": "fictional question"}
LOOK = {"mode": "agy", "png": base64.b64encode(PIC).decode()}


def result(reply="ok"):
    return {"event": "result", "result": {"status": "SUCCESS", "response": reply}}


def read(path):
    return {"event": "step_update", "step_update": {"step_type": "tool", "state": "DONE",
            "tool_info": {"name": "read_file", "parameters": {"Path": str(path), "ImageOptions": {}}}}}


def stream(*events):
    return b"".join(json.dumps(obj, ensure_ascii=False).encode()+b"\n" for obj in events)


class Antigravity(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.home = Path(work.name)
        self.history = self.home / "tutor"
        self.path = self.home / ("agy/bin/agy.exe" if os.name == "nt" else ".gemini/bin/agy")
        if os.name == "nt":
            local = patch.dict(os.environ, {"LOCALAPPDATA": str(self.home)})
            local.start()
            self.addCleanup(local.stop)
        self.path.parent.mkdir(parents=True)
        self.path.write_text("not an executable application")
        self.path.chmod(0o700)
        self.calls = []
        self.checked = 0
        self.invalid = False
        self.dirs = []
        self.send = lambda folder: stream(result())
        self.exit = 0
        for mock in (patch.object(Path, "home", return_value=self.home),
                     patch.object(worker, "p", self.history),
                     patch.object(subprocess, "run", side_effect=self.execute),
                     patch.object(worker, "via_api", side_effect=AssertionError),
                     patch.object(worker, "subscribed", side_effect=AssertionError),
                     patch.object(worker, "request_help", side_effect=AssertionError)):
            mock.start()
            self.addCleanup(mock.stop)

    def execute(self, command, **opts):
        if os.name == "nt" and command[0].endswith("powershell.exe"):
            self.checked += 1
            self.assertEqual(opts["env"]["INK_SIGNED_CLI"], str(self.path))
            self.assertIn("Get-AuthenticodeSignature",command[-1])
            self.assertIn("Google LLC",command[-1])
            self.assertIn("-NoProfile",command)
            return subprocess.CompletedProcess(command, int(self.invalid))
        if command[0] == "/usr/bin/codesign":
            self.checked += 1
            self.assertEqual(command[-1], str(self.path))
            self.assertIn("EQHXZ8M8AV", command[-2])
            self.assertIn('identifier "cli"', command[-2])
            return subprocess.CompletedProcess(command, int(self.invalid))
        self.assertEqual(self.checked, len(self.calls)+1)
        self.assertEqual(command[0], str(self.path))
        if os.name == "nt":
            self.assertTrue(set(opts["env"]) <= {"SystemRoot","USERPROFILE","LOCALAPPDATA","APPDATA","TEMP","TMP",
                "ProgramData","SystemDrive","COMSPEC","HOME","PATH","LANG"})
            self.assertNotIn("INK_SIGNED_CLI", opts["env"])
        else:
            self.assertEqual(set(opts["env"]), {"HOME","LANG","PATH"})
        self.assertNotIn("fictional", str(command))
        self.assertIn("--disable-slash-commands", command)
        self.assertIn("--sandbox", command)
        self.assertIn("--no-server", command)
        self.assertEqual(command[command.index("--input-format")+1], "stream-json")
        self.assertEqual(command[command.index("--output-format")+1], "stream-json")
        self.assertEqual(command[command.index("--model")+1], agy.MODEL)
        self.assertNotIn("--dangerously-skip-permissions", command)
        policy = json.loads(command[command.index("--settings")+1])
        self.assertFalse(policy["useG1Credits"])
        self.assertFalse(policy["allowNonWorkspaceAccess"])
        for rule in ("command(*)","read_url(*)","execute_url(*)","mcp(*)","write_file(*)"):
            self.assertIn(rule, policy["permissions"]["deny"])
        folder = Path(opts["cwd"])
        if os.name != "nt": self.assertEqual(folder.stat().st_mode & 0o077, 0)
        self.dirs.append(folder)
        envelope = json.loads(opts["input"])
        self.assertEqual(envelope["event"], "user")
        prompt = envelope["message"]["content"]
        self.assertNotIn("never-include-this",prompt)
        self.calls.append(prompt)
        sketch = folder/"sketch.png"
        if sketch.exists():
            self.assertEqual(sketch.read_bytes(), PIC)
            if os.name != "nt": self.assertEqual(sketch.stat().st_mode & 0o077, 0)
            self.assertEqual(list(folder.iterdir()), [sketch])
            self.assertIn("sketch.png", prompt)
            self.assertEqual(policy["permissions"]["allow"], [f"read_file({sketch})"])
        else:
            self.assertEqual(list(folder.iterdir()), [])
            self.assertIn("read_file(*)",policy["permissions"]["deny"])
            self.assertEqual(policy["toolPermission"], "strict")
        raw = self.send(folder)
        return subprocess.CompletedProcess(command, self.exit, raw, b"")

    def tearDown(self):
        for d in self.dirs:
            self.assertFalse(d.exists())

    def test_text_and_no_credentials(self):
        self.assertEqual(worker.handle(dict(TEXT, key="never-include-this", pairing="never-include-this")), {"ok": True})
        self.assertIn("fictional question", self.calls[0])
        self.assertNotIn("sketch.png", self.calls[0])
        saved = (self.history/"notes.json").read_text()
        self.assertIn("Antigravity", saved)
        self.assertNotIn("never-include-this",saved)

    def test_image_requires_exact_read_and_preserves_lesson(self):
        self.send = lambda d: stream({"event":"init"},read(d/"sketch.png"),result("[纠错] revise\n[进展] step"))
        reply = worker.handle(dict(LOOK, lesson={"title":"fictional lesson"}))
        self.assertEqual(reply, {"ok":True,"correction":True,"step":"step"})
        self.assertIn("fictional lesson",self.calls[0])
        self.assertNotIn(LOOK["png"],(self.history/"notes.json").read_text())

    def test_missing_wrong_or_failed_read_is_not_a_quiet_review(self):
        bad = read("sketch.png")
        bad["step_update"]["tool_info"]["error"] = {"message":"PRIVATE"}
        command = read("sketch.png")
        command["step_update"]["tool_info"]["name"] = "run_command"
        for first in ({"event":"init"}, read("different.png"), read("../sketch.png"), bad, command):
            self.send = lambda _: stream(first,result("看过了，继续。"))
            reply = worker.handle(dict(LOOK, automatic=True))
            self.assertIn("error",reply)
            self.assertNotIn("PRIVATE",str(reply))
        self.assertFalse(self.history.exists())

    def test_verified_quiet_automatic_and_manual(self):
        self.send = lambda _: stream(read("sketch.png"),result("看过了，继续。"))
        self.assertEqual(worker.handle(dict(LOOK, automatic=True)), {"quiet":True})
        self.assertFalse(self.history.exists())
        self.assertEqual(worker.handle(LOOK), {"ok":True})
        self.assertNotEqual(*self.dirs)

    def test_no_tools_for_text(self):
        self.send = lambda _: stream(read("sketch.png"),result())
        self.assertIn("error",worker.handle(TEXT))
        self.assertFalse(self.history.exists())

    def test_missing_cli_and_bad_signature_stop_before_send(self):
        self.invalid = True
        self.assertIn("签名",worker.handle(LOOK)["error"])
        self.path.unlink()
        self.assertIn("安装",worker.handle(TEXT)["error"])
        self.assertEqual(self.calls,[])

    def test_no_auto_fallback_even_on_quota_or_bad_login(self):
        self.exit = 1
        for text,expected in (("quota exhausted","额度"),("authentication required","登录"),
                              ("invalid model","版本"),("internal","完整")):
            self.send = lambda _: stream({"event":"result","result":{"status":"ERROR","error":"PRIVATE "+text}})
            error = worker.handle(TEXT)["error"]
            self.assertIn(expected,error)
            self.assertNotIn("PRIVATE",error)
        self.assertEqual(len(self.calls),4)
        self.assertFalse(self.history.exists())

    def test_timeout_cleanup(self):
        def timeout(_):
            raise subprocess.TimeoutExpired("PRIVATE", 5)
        self.send = timeout
        self.assertIn("超时",worker.handle(LOOK)["error"])
        self.assertEqual(len(self.calls),1)

    def test_bad_stream_and_duplicate_final_never_published(self):
        for raw in (b"broken PRIVATE",stream(result(),result()),stream(result(),read("sketch.png"))):
            self.send = lambda _: raw
            error = worker.handle(TEXT)["error"]
            self.assertNotIn("PRIVATE",error)
        self.assertFalse(self.history.exists())


if __name__ == "__main__":
    unittest.main()
