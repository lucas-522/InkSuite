"""Local message history storage module."""

import json
import os
from pathlib import Path
import tempfile
from contextlib import contextmanager
from notice_log import append_notice
from typing import Dict, List, Optional, Union

__all__ = ["publish", "send_lock"]


@contextmanager
def send_lock(directory):
    """Serialize bridge/worker updates on Windows as well as POSIX."""
    with (directory / ".send.lock").open("a+b") as stream:
        if os.name == "nt":
            import msvcrt
            stream.seek(0)
            msvcrt.locking(stream.fileno(), msvcrt.LK_LOCK, 1)
            try:
                yield
            finally:
                stream.seek(0)
                msvcrt.locking(stream.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            import fcntl
            fcntl.flock(stream, fcntl.LOCK_EX)
            yield


def _normalize_path(path: Union[str, Path]) -> Path:
    if isinstance(path, Path):
        if not str(path).strip():
            raise ValueError("path must not be empty")
        return path
    if isinstance(path, str):
        if not path.strip():
            raise ValueError("path must not be empty")
        return Path(path)
    raise ValueError("path must be a string or pathlib.Path")


def _load_history(target: Path) -> List[Dict[str, str]]:
    try:
        raw_text = target.read_text(encoding="utf-8")
    except FileNotFoundError:
        return []
    except UnicodeDecodeError as exc:
        raise ValueError("history file is not valid UTF-8") from exc

    try:
        data = json.loads(raw_text)
    except json.JSONDecodeError as exc:
        raise ValueError("history file contains invalid JSON") from exc

    if not isinstance(data, dict) or set(data.keys()) != {"items"}:
        raise ValueError("history JSON must be an object containing only 'items'")

    raw_items = data["items"]
    if not isinstance(raw_items, list):
        raise ValueError("history 'items' field must be a list")

    return raw_items


def _atomic_write_text(target: Path, content: str) -> None:
    parent = target.parent
    parent.mkdir(parents=True, exist_ok=True)
    tmp_path: Optional[Path] = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            newline="\n",
            dir=os.fspath(parent),
            prefix=f".{target.name}.",
            suffix=".tmp",
            delete=False,
        ) as tmp_file:
            tmp_path = Path(tmp_file.name)
            tmp_file.write(content)
            tmp_file.flush()
            os.fsync(tmp_file.fileno())
        os.replace(tmp_path, target)
    except BaseException:
        if tmp_path is not None:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise


def publish(path: Union[str, Path], title: str, body: str, limit: int = 12,
            request_id: Optional[str] = None) -> bool:
    """Deduplicate automatic notices by content, manual replies by request."""
    target = _normalize_path(path)
    updated_items, added = append_notice(_load_history(target), title, body, request_id, limit)
    if not added:
        return False
    payload = json.dumps({"items": updated_items}, ensure_ascii=False, separators=(",", ":"))
    _atomic_write_text(target, payload)
    return True
