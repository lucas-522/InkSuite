"""Pure validation and extraction for UTF-8 JSON Lines CLI result streams."""

from __future__ import annotations

import json
from typing import Final

MAX_INPUT_BYTES: Final[int] = 2 * 1024 * 1024
MAX_RESPONSE_CHARS: Final[int] = 12000
_TERMINAL_EVENT: Final[str] = "result"
_SUCCESS_STATUS: Final[str] = "SUCCESS"


class _StrictJSONError(Exception):
    """Internal marker carrying only static, non-echoing error messages."""


def _reject_json_constant(_token: str) -> object:
    raise _StrictJSONError("Invalid JSON constant.")


def _strict_object_pairs_hook(pairs: list[tuple[str, object]]) -> dict[str, object]:
    obj: dict[str, object] = {}
    for key, value in pairs:
        if key in obj:
            raise _StrictJSONError("Duplicate key in JSON object.")
        obj[key] = value
    return obj


def _has_non_empty_error(value: object) -> bool:
    if value is None:
        return False
    if isinstance(value, str):
        return bool(value.strip())
    if isinstance(value, (dict, list)):
        return len(value) > 0
    return True


def _parse_json_object_line(line: str) -> dict[str, object]:
    try:
        parsed = json.loads(
            line,
            object_pairs_hook=_strict_object_pairs_hook,
            parse_constant=_reject_json_constant,
        )
    except _StrictJSONError as exc:
        raise ValueError(str(exc)) from None
    except (json.JSONDecodeError, RecursionError):
        raise ValueError("Malformed JSON line.") from None

    if not isinstance(parsed, dict):
        raise ValueError("Each non-empty line must be a JSON object.")
    stack = [(parsed, 1)]
    while stack:
        node, depth = stack.pop()
        if depth > 64:
            raise ValueError("Excessive nesting.")
        children = node.values() if isinstance(node, dict) else node
        stack.extend((child, depth+1) for child in children if isinstance(child, (dict, list)))
    return parsed


def _extract_from_terminal_event(event_obj: dict[str, object]) -> str:
    if "error" in event_obj and _has_non_empty_error(event_obj["error"]):
        raise ValueError("Terminal result event contains an error.")

    result_obj = event_obj.get("result")
    if not isinstance(result_obj, dict):
        raise ValueError("Missing or invalid result object.")

    if "error" in result_obj and _has_non_empty_error(result_obj["error"]):
        raise ValueError("Result payload contains an error.")

    status = result_obj.get("status")
    if not isinstance(status, str) or status != _SUCCESS_STATUS:
        raise ValueError("Missing or non-success result status.")

    response = result_obj.get("response")
    if not isinstance(response, str):
        raise ValueError("Missing or invalid response text.")

    cleaned = response.strip()
    if not cleaned:
        raise ValueError("Response text must not be blank.")
    if len(cleaned) > MAX_RESPONSE_CHARS:
        raise ValueError("Response text exceeds maximum allowed length.")

    try:
        cleaned.encode("utf-8")
    except UnicodeEncodeError:
        raise ValueError("Response text contains invalid Unicode.") from None

    return cleaned


def _extract_result(data: bytes, exit_code: int) -> str:
    """Validate a UTF-8 JSON Lines CLI stream and extract the terminal response.

    Args:
        data: Raw UTF-8 encoded JSON Lines byte stream (at most 2 MiB).
        exit_code: Process exit status code (must be integer 0).

    Returns:
        The stripped terminal response text, preserving internal newlines and formulas.

    Raises:
        ValueError: If validation fails for any reason, without echoing input.
    """
    if not isinstance(data, bytes):
        raise ValueError("Input data must be bytes.")
    if isinstance(exit_code, bool) or not isinstance(exit_code, int):
        raise ValueError("Exit code must be an integer.")
    if exit_code != 0:
        raise ValueError("Non-zero exit code.")
    if len(data) > MAX_INPUT_BYTES:
        raise ValueError("Input payload exceeds maximum allowed size.")

    try:
        text = data.decode("utf-8", errors="strict")
    except UnicodeDecodeError:
        raise ValueError("Input data is not valid UTF-8.") from None

    terminal_event: dict[str, object] | None = None

    for raw_line in text.split("\n"):
        line = raw_line[:-1] if raw_line.endswith("\r") else raw_line
        if not line.strip(" \t\r"):
            continue

        obj = _parse_json_object_line(line)

        if "event" in obj:
            event_name = obj["event"]
            if not isinstance(event_name, str) or not event_name.strip():
                raise ValueError("Invalid event field.")
        else:
            event_name = None

        if event_name == _TERMINAL_EVENT:
            if terminal_event is not None:
                raise ValueError("Duplicate terminal result event.")
            terminal_event = obj
        elif terminal_event is not None:
            raise ValueError("Unexpected event after terminal result.")

    if terminal_event is None:
        raise ValueError("Missing terminal result event.")

    return _extract_from_terminal_event(terminal_event)


def extract_result(data: bytes, exit_code: int) -> str:
    """Discard the parser exception context, which can hold sensitive raw bytes."""
    try:
        return _extract_result(data, exit_code)
    except (ValueError, RecursionError, OverflowError):
        pass
    raise ValueError("Invalid or incomplete response stream.")
