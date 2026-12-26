"""Exercise both provider boundaries offline. No real prompts, credentials, or network."""
import base64
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

import ai_worker as ai

IMAGE = base64.b64encode(b"\x89PNG\r\n\x1a\nsynthetic").decode()
TEXT = r"试试 \(\dfrac{1}{2}\) 。"
API = {"mode": "api", "key": "fictional-only", "model": "example-vision"}
CHAT = {"mode": "subscription", "text": "积分从哪一步开始？"}


class Providers(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name)
        for obj, attr, value in [(ai, "p", self.base), (ai, "bundled_cli", lambda: "codex")]:
            mock = patch.object(obj, attr, value)
            mock.start()
            self.addCleanup(mock.stop)
        self.transport = patch.object(ai.http.client, "HTTPSConnection")
        self.connect = self.transport.start()
        self.addCleanup(self.transport.stop)
        self.conn = self.connect.return_value
        self.r = self.conn.getresponse.return_value
        self.r.status = 200
        self.r.read.return_value = json.dumps({
            "status": "completed", "output": [
                {"type": "reasoning", "text": "hidden"},
                {"type": "message", "role": "assistant", "content": [
                    {"type": "output_text", "text": TEXT}]}]}).encode()
        proc = patch.object(ai.subprocess, "run")
        self.cli = proc.start()
        self.addCleanup(proc.stop)

    def test_image_response_and_persistence(self):
        self.assertEqual(ai.handle(dict(API, png=IMAGE)), {"ok": True})
        self.connect.assert_called_once_with("api.openai.com", timeout=90)
        method, path, data, headers = self.conn.request.call_args.args
        self.assertEqual((method, path), ("POST", "/v1/responses"))
        self.assertEqual(headers["Authorization"], "Bearer " + API["key"])
        self.assertNotIn(API["key"].encode(), data)
        body = json.loads(data)
        self.assertIs(body["store"], False)
        parts = body["input"][0]["content"]
        self.assertEqual(parts[1]["image_url"], "data:image/png;base64," + IMAGE)
        self.assertEqual(json.loads((self.base/"notes.json").read_text())["items"][0]["body"], TEXT)
        for f in self.base.iterdir():
            self.assertNotIn(API["key"], f.read_text())
            self.assertNotIn(IMAGE, f.read_text())
        self.cli.assert_not_called()

    def test_text_contains_no_ink(self):
        self.assertEqual(ai.answer(dict(API, text="求提示")), TEXT)
        content = json.loads(self.conn.request.call_args.args[2])["input"][0]["content"]
        self.assertEqual([v["type"] for v in content], ["input_text"])
        self.assertIn("求提示", content[0]["text"])

    def test_api_no_redirect_retry_or_fallback(self):
        for status in [302, 401, 429, 503]:
            self.r.status = status
            self.assertIn("error", ai.handle(dict(API, text="推导")))
        self.assertEqual(self.connect.call_count, 4)
        self.cli.assert_not_called()
        self.assertFalse((self.base/"notes.json").exists())

    def test_incomplete_response_does_not_create_an_ack(self):
        for body in [{"status": "in_progress", "output_text": "partial"},
                     {"status": "completed", "output": [{"type": "refusal"}]}, {}]:
            self.r.read.return_value = json.dumps(body).encode()
            self.assertIn("error", ai.handle(dict(API, png=IMAGE)))
        self.assertFalse((self.base/"notes.json").exists())

    def test_invalid_input_never_sends(self):
        for req in [dict(CHAT, png=IMAGE), dict(CHAT, text=" "), dict(CHAT, text="x"*3501),
                    dict(API, png="ZW1wdHk="), dict(API, key="bad\nvalue", text="x"),
                    dict(CHAT, mode="local"), dict(CHAT, mode="unknown")]:
            self.assertIn("error", ai.handle(req))
        self.connect.assert_not_called()
        self.cli.assert_not_called()

    def test_api_login_cannot_run_subscription(self):
        self.cli.return_value = subprocess.CompletedProcess([], 0, b"", b"Logged in using an API key")
        self.assertIn("登录 ChatGPT", ai.handle(CHAT)["error"])
        self.assertEqual(self.cli.call_count, 1)
        self.connect.assert_not_called()

    def test_subscription_isolated_temp_image(self):
        paths = []
        def run(args, **kw):
            if args[1] == "login":
                return subprocess.CompletedProcess([], 0, b"", b"Logged in using ChatGPT")
            self.assertEqual(args[1], "exec")
            self.assertIn('forced_login_method="chatgpt"', args)
            self.assertIn("--ignore-user-config", args)
            self.assertEqual(args[args.index("--sandbox")+1], "read-only")
            self.assertIn("--ephemeral", args)
            self.assertNotIn("OPENAI_API_KEY", kw["env"])
            self.assertIn(ai.REVIEW.encode(), kw["input"])
            image = Path(args[args.index("--image")+1])
            paths.append(image)
            self.assertEqual(image.read_bytes(), base64.b64decode(IMAGE))
            Path(args[args.index("--output-last-message")+1]).write_text("看过了，继续。")
            return subprocess.CompletedProcess([], 0)
        self.cli.side_effect = run
        with patch.dict(os.environ, {"OPENAI_API_KEY": "ignored"}):
            self.assertEqual(ai.answer({"mode": "subscription", "png": IMAGE}), "看过了，继续。")
        self.assertFalse(paths[0].parent.exists())
        self.connect.assert_not_called()

    def test_no_secret_echo(self):
        self.connect.side_effect = RuntimeError(API["key"])
        result = ai.handle(dict(API, text="x"))
        self.assertIn("error", result)
        self.assertNotIn(API["key"], str(result))

    def test_timeout_no_retry(self):
        self.cli.side_effect = subprocess.TimeoutExpired("test", 10)
        self.assertIn("超时", ai.handle(CHAT)["error"])
        self.assertEqual(self.cli.call_count, 1)
        self.connect.assert_not_called()

    def test_auto_quiet_does_not_publish_but_manual_always_replies(self):
        with patch.object(ai,"answer",return_value="看过了，继续。"):
            self.assertEqual(ai.handle(dict(API,png=IMAGE,automatic=True)), {"quiet": True})
            self.assertFalse((self.base/"notes.json").exists())
            self.assertEqual(ai.handle(dict(API,png=IMAGE)), {"ok": True})
            self.assertEqual(ai.handle(dict(API,png=IMAGE)), {"ok": True})
            self.assertEqual(len(json.loads((self.base/"notes.json").read_text())["items"]), 2)

    def test_auto_distinct_and_repeat(self):
        with patch.object(ai,"answer",return_value="留意分母。"):
            self.assertEqual(ai.handle(dict(API,png=IMAGE,automatic=True)), {"ok": True})
            self.assertEqual(ai.handle(dict(API,png=IMAGE,automatic=True)), {"duplicate": True})
            history = json.loads((self.base/"notes.json").read_text())["items"]
            self.assertEqual(len(history), 1)
            self.assertIn("自动点评",history[0]["title"])

    def test_lesson_only_on_opt_in_and_no_image_for_text(self):
        lesson = {"title":"case-A", "题目":"example-only", "教学偏好":"一个提示"}
        req = dict(API, text="hint?", lesson=lesson)
        self.assertEqual(ai.answer(req), TEXT)
        parts = json.loads(self.conn.request.call_args.args[2])["input"][0]["content"]
        self.assertEqual(len(parts), 1)
        self.assertIn("example-only", parts[0]["text"])
        ai.answer(dict(API, text="next"))
        parts = json.loads(self.conn.request.call_args.args[2])["input"][0]["content"]
        self.assertNotIn("example-only", parts[0]["text"])
        with patch.object(ai,"answer",return_value="[纠错]检查负号。\n[进展]第二步缺负号"):
            self.assertEqual(ai.handle(req), {"ok":True,"step":"第二步缺负号","correction":True})
        note = json.loads((self.base/"notes.json").read_text())["items"][-1]
        self.assertEqual(note["body"], "检查负号。")
        self.assertIn("case-A", note["title"])

    def test_contradictory_ack_is_rejected(self):
        with patch.object(ai,"answer",return_value="[纠错]看过了，继续。"):
            for auto in (False, True):
                self.assertIn("error",ai.handle(dict(API,png=IMAGE,automatic=auto)))
        self.assertFalse((self.base/"notes.json").exists())

    def test_progress_without_notice(self):
        with patch.object(ai,"answer",return_value="看过了，继续。\n[进展]已列出条件"):
            result = ai.handle(dict(API, png=IMAGE, lesson={"title":"B"}, automatic=True))
        self.assertEqual(result, {"quiet":True,"step":"已列出条件"})
        self.assertFalse((self.base/"notes.json").exists())

    def test_missing_cli_fails_closed(self):
        with patch.object(ai,"bundled_cli",return_value=None):
            self.assertIn("缺少", ai.handle(CHAT)["error"])
            self.connect.assert_not_called()
            self.cli.assert_not_called()
