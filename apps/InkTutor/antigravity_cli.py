"""One signed Antigravity CLI request in its own temporary workspace.

The headless stream only accepts text. For images, require a successful
read of the temporary sketch before accepting the answer.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile

from stream_result import extract_result

MODEL = "gemini-4-neon-medium"
REQUIREMENT = ('anchor apple generic and identifier "cli" and '
               'certificate leaf[subject.OU] = "EQHXZ8M8AV"')
TIMEOUT = 130


class AssistantError(Exception):
    """Fixed, non-sensitive UI messages."""


def environment():
    if os.name == "nt":
        env = {key: os.environ[key] for key in ("SystemRoot", "USERPROFILE", "LOCALAPPDATA", "APPDATA",
               "TEMP", "TMP", "ProgramData", "SystemDrive", "COMSPEC") if key in os.environ}
        env.update(HOME=str(Path.home()), PATH=str(Path(os.environ["SystemRoot"]) / "System32"), LANG="en_US.UTF-8")
        return env
    return {"HOME": str(Path.home()), "PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LANG": "en_US.UTF-8"}


def executable():
    if os.name == "nt":
        # No shell interpolation, PATH lookup or user-specified executable. Verify for each request.
        env = environment()
        choices = (Path(env["LOCALAPPDATA"]) / "agy/bin/agy.exe", Path.home() / ".gemini/bin/agy.exe")
        cli = next((p for p in choices if p.is_file()), None)
        if cli is None:
            raise AssistantError("请先安装 Google Antigravity CLI 并登录")
        ps = Path(env["SystemRoot"]) / "System32/WindowsPowerShell/v1.0/powershell.exe"
        verify = ("$ErrorActionPreference='Stop'; $sig=Get-AuthenticodeSignature -LiteralPath $env:INK_SIGNED_CLI; "
                  "if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.GetNameInfo('SimpleName',$false) "
                  "-cne 'Google LLC'){ exit 1 };exit 0")
        checked = subprocess.run([str(ps), "-NoLogo", "-NoProfile", "-NonInteractive", "-Command", verify],
                                 env=dict(env, INK_SIGNED_CLI=str(cli)), stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 creationflags=subprocess.CREATE_NO_WINDOW, timeout=15)
        if checked.returncode:
            raise AssistantError("Antigravity CLI 签名验证失败，未发送")
        return str(cli)
    cli = Path.home() / ".gemini/bin/agy"
    if not cli.is_file() or not os.access(cli, os.X_OK):
        raise AssistantError("请先安装 Google Antigravity CLI 并登录")
    checked = subprocess.run(["/usr/bin/codesign", "--verify", "--strict", "-R=" + REQUIREMENT, str(cli)],
                             env=environment(), stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                             stderr=subprocess.DEVNULL, timeout=12)
    if checked.returncode != 0:
        raise AssistantError("Antigravity CLI 签名验证失败，未发送")
    return str(cli)


def settings(sketch):
    deny = ["write_file(*)", "command(*)", "read_url(*)", "execute_url(*)", "mcp(*)"]
    allow = []
    if sketch is None:
        deny.append("read_file(*)")
    else:
        allow.append(f"read_file({sketch})")
        if os.name != "nt":
            deny.extend(["read_file(/Users)", "read_file(/Volumes)", "read_file(/Applications)"])
    return {"useG1Credits": False, "agentMode": "", "allowNonWorkspaceAccess": False,
            "toolPermission": "request-review" if sketch else "strict",
            "permissions": {"deny": deny, "allow": allow, "ask": []}}


def classify(stdout, stderr):
    # Never display raw CLI output, model input or credentials.
    diagnostic = stderr[:8192].lower()
    for line in stdout[:2 * 1024 * 1024].splitlines():
        try:
            event = json.loads(line)
            if isinstance(event, dict) and event.get("event") == "result":
                diagnostic += str(event["result"].get("error", "")).lower().encode()[:8192]
        except (ValueError, TypeError, KeyError, AttributeError, RecursionError):
            continue
    if any(term in diagnostic for term in (b"quota", b"exhausted", b"rate limit", b"429")):
        return "Antigravity 额度不足或限流，未重试"
    if any(term in diagnostic for term in (b"authentication", b"login", b"sign in", b"unauthenticated")):
        return "请先在 Antigravity CLI 登录 Google 账号"
    if any(term in diagnostic for term in (b"unknown flag", b"invalid model", b"unsupported flag")):
        return "请检查 Antigravity CLI 版本和模型权限"
    return "Antigravity 未返回完整回复，请检查登录和网络"


def check_tools(data, sketch):
    viewed = False
    for line in data.splitlines():
        if not line.strip():
            continue
        event = json.loads(line)
        if event.get("event") != "step_update":
            continue
        step = event.get("step_update")
        if not isinstance(step, dict) or step.get("state") != "DONE":
            continue
        if step.get("step_type") == "subagent" or step.get("subagent_info"):
            raise AssistantError("助手使用了非预期的工具，已丢弃回复")
        if step.get("step_type") != "tool" and not step.get("tool_info"):
            continue
        tool = step.get("tool_info") or {}
        args = tool.get("parameters") or {}
        target = args.get("AbsolutePath") or args.get("Path") or args.get("path")
        if (not sketch or tool.get("name") not in ("read_file", "view_file") or tool.get("error")
                or not isinstance(target, str) or (sketch.parent / target).resolve() != sketch):
            raise AssistantError("助手的工具记录不符，已丢弃回复")
        viewed = True
    if sketch and not viewed:
        raise AssistantError("未确认助手读到笔迹，请重试")


def request(prompt, image):
    cli = executable()
    with tempfile.TemporaryDirectory(dir=None if os.name == "nt" else "/private/tmp", prefix="ink-view-") as folder:
        sketch = None
        if image:
            sketch = Path(folder) / "sketch.png"
            with sketch.open("xb") as output:
                if os.name != "nt":
                    os.fchmod(output.fileno(), 0o600)
                output.write(image)
            prompt = ("请首先且只用一次 read_file 查看当前工作目录的 sketch.png 图片。"
                      "只读此文件，不运行命令或使用其他工具。看不到图请明确说明。"
                      "按以下要求直接给出点评，不要叙述工具调用。\n" + prompt)
        options = json.dumps(settings(sketch), separators=(",", ":"))
        command = [cli, "--no-server", "--input-format", "stream-json", "--output-format", "stream-json",
                   "--disable-slash-commands", "--sandbox", "--settings", options, "--model", MODEL,
                   "--print-timeout", "115s"]
        message = json.dumps({"event": "user", "message": {"content": prompt}}, ensure_ascii=False)
        run = subprocess.run(command, cwd=folder, env=environment(), input=(message + "\n").encode(),
                             capture_output=True, timeout=TIMEOUT, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        try:
            reply = extract_result(run.stdout, run.returncode)
            check_tools(run.stdout, sketch)
        except (ValueError, AttributeError, RecursionError, TypeError):
            raise AssistantError(classify(run.stdout, run.stderr)) from None
        return reply
