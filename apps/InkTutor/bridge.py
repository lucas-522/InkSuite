"""Courier for the local tutoring panel. Only a tutor's explicit reply acknowledges a look."""
import os
import json
from pathlib import Path
import re
import sys
import time

from history import publish, send_lock

p = (Path(os.environ["LOCALAPPDATA"]) if os.name == "nt" else
     Path.home() / "Library/Application Support") / "InkSuite/Tutor"
LOOK = re.compile(r"look-([0-9]{13})-[A-F0-9]{8}")
ACK = "看过了，继续。"
MERGE_MS = 500


def shares_auto(ident):
    """A near-simultaneous look may use an already delivered automatic observation."""
    match = LOOK.fullmatch(ident)
    if not match:
        return False
    try:
        event = json.loads((p / ".ink-auto").read_text())
        stamp = (p / "reviews" / (ident + ".stamp")).read_text()
        return (abs(int(match.group(1)) - event["ms"]) < MERGE_MS
                and stamp == event["source"] and time.time() - event["ms"]/1000 < 90)
    except (OSError, ValueError, KeyError, TypeError):
        return False


def check():
    out = []
    for f in sorted((p / "reviews").glob("look-*.png")):
        if LOOK.fullmatch(f.stem) and not f.is_symlink():
            out.append({"id": f.stem, "type": "look", "reuse_auto": shares_auto(f.stem),
                        "text": "查看本次画布，必须单独回复"})
            break  # Only pair the oldest pending request with its own image.
    for f in sorted((p / "questions").glob("*.txt")):
        out.append({"id": f.stem, "text": f.read_text(encoding="utf-8")[:5000]})
    return out


def ping():
    p.mkdir(mode=0o700,parents=True,exist_ok=True)
    (p / "pulse").touch()


def reply(title, body, ids):
    looks = [i for i in ids if i.startswith("look-")]
    if looks and (len(ids) != 1 or not LOOK.fullmatch(looks[0])):
        raise ValueError("每次查看请单独回复")
    ident = looks[0] if looks else None
    # A second sender cannot race between appending the reply and clearing the request.
    p.mkdir(mode=0o700,parents=True,exist_ok=True)
    with send_lock(p):
        if not ids:
            # An automatic comment in flight can satisfy the matching manual tap once.
            pending = check()
            if pending and pending[0].get("reuse_auto"):
                ident = pending[0]["id"]
        if ident:
            image = p / "reviews" / (ident + ".png")
            if not image.is_file() or image.is_symlink():
                raise ValueError("找不到待回复的查看请求")
            epoch = int(LOOK.fullmatch(ident).group(1)) / 1000
            stamp = time.strftime("%H:%M:%S", time.localtime(epoch))
            title = stamp + "  ·  " + title
        posted = publish(p / "notes.json", title, body, 24, request_id=ident)
        if ident:
            image.unlink(missing_ok=True)
            image.with_suffix(".stamp").unlink(missing_ok=True)
        else:
            for f in (p / "questions").glob("*.txt"):
                if f.stem in ids:
                    f.rename(f.with_suffix(".answered"))
        ping()
        return posted


if __name__ == "__main__":
    action = sys.argv[1]
    if action in ("send", "ok"):
        if action == "ok":
            if len(sys.argv) != 3 or not LOOK.fullmatch(sys.argv[2]):
                raise SystemExit("用法: bridge.py ok look-…")
            posted = reply("草稿点评", ACK, [sys.argv[2]])
        else:
            posted = reply(sys.argv[2], sys.stdin.read().strip(), sys.argv[3:])
        print("updated" if posted else "duplicate")
    elif action == "check":
        ping()
        end = time.monotonic() + min(35, float(sys.argv[2]) if len(sys.argv)>2 else 0)
        while not (q := check()) and time.monotonic() < end:
            time.sleep(.35)
        ping()
        print(json.dumps(q, ensure_ascii=False))
    elif action == "stop":
        (p / "pulse").unlink(missing_ok=True)
        (p / ".ink-auto").unlink(missing_ok=True)
