"""Normalize AI text responses from OpenAI-style decoded JSON dictionaries."""

from typing import Any, Dict, List

__all__ = ["extract_text"]

_FAILED_STATUSES = frozenset({"failed", "incomplete", "cancelled", "canceled"})


def _is_non_empty(value: Any) -> bool:
    """Return True when a field carries a non-empty value."""
    if value is None:
        return False
    if isinstance(value, bool):
        return value
    if isinstance(value, str):
        return bool(value.strip())
    if isinstance(value, (dict, list, tuple, set)):
        return len(value) > 0
    return True


def _normalize_newlines(text: str) -> str:
    """Normalize CRLF and CR line endings to LF while preserving internal newlines."""
    return text.replace("\r\n", "\n").replace("\r", "\n")


def _validate_status(status: Any) -> None:
    """Raise ValueError without echoing input if status is malformed or unsuccessful."""
    if status is None:
        return
    if not isinstance(status, str):
        raise ValueError("Invalid status field.")
    if status.strip().lower() in _FAILED_STATUSES:
        raise ValueError("Response status indicates an incomplete or failed result.")


def _extract_from_output(output: Any) -> List[str]:
    """Extract ordered non-empty assistant output_text fragments from Responses API output."""
    if not isinstance(output, list):
        raise ValueError("Invalid output field structure.")

    fragments: List[str] = []
    for item in output:
        if not isinstance(item, dict):
            raise ValueError("Invalid output item structure.")

        item_type = item.get("type")
        if not isinstance(item_type, str) or not item_type.strip():
            raise ValueError("Output item has an invalid type.")

        if item_type == "refusal":
            raise ValueError("Response contains a refusal.")
        if item_type == "error":
            raise ValueError("Response contains an error item.")
        if item_type != "message":
            continue

        _validate_status(item.get("status"))
        if _is_non_empty(item.get("error")):
            raise ValueError("Output message contains an error.")
        if _is_non_empty(item.get("refusal")):
            raise ValueError("Output message contains a refusal.")

        role = item.get("role")
        if role is not None:
            if not isinstance(role, str):
                raise ValueError("Output message has an invalid role.")
            if role != "assistant":
                continue

        content = item.get("content")
        if not isinstance(content, list):
            raise ValueError("Output message content must be a list.")

        for part in content:
            if not isinstance(part, dict):
                raise ValueError("Invalid message content part structure.")

            part_type = part.get("type")
            if not isinstance(part_type, str) or not part_type.strip():
                raise ValueError("Message content part has an invalid type.")

            if _is_non_empty(part.get("error")):
                raise ValueError("Message content part contains an error.")
            if part_type == "refusal" or _is_non_empty(part.get("refusal")):
                raise ValueError("Response contains a refusal.")
            if part_type == "error":
                raise ValueError("Response contains an error part.")
            if part_type != "output_text":
                continue

            if "text" not in part or not isinstance(part["text"], str):
                raise ValueError("Invalid output_text payload.")

            normalized = _normalize_newlines(part["text"])
            if normalized.strip():
                fragments.append(normalized)

    return fragments


def _extract_from_top_level_output_text(output_text: Any) -> str:
    """Extract text from top-level output_text field, returning an empty string if blank."""
    if not isinstance(output_text, str):
        raise ValueError("Invalid top-level output_text field.")
    normalized = _normalize_newlines(output_text)
    return normalized if normalized.strip() else ""


def _extract_from_choices(choices: Any) -> str:
    """Extract assistant reply text from Chat Completions choices[0].message.content."""
    if not isinstance(choices, list):
        raise ValueError("Invalid choices field structure.")
    if not choices:
        raise ValueError("Choices list is empty.")

    first_choice = choices[0]
    if not isinstance(first_choice, dict):
        raise ValueError("Invalid choice item structure.")

    _validate_status(first_choice.get("status"))
    if _is_non_empty(first_choice.get("error")):
        raise ValueError("Choice contains an error.")

    finish_reason = first_choice.get("finish_reason")
    if finish_reason is not None:
        if not isinstance(finish_reason, str):
            raise ValueError("Invalid finish_reason field.")
        if finish_reason.strip().lower() in _FAILED_STATUSES:
            raise ValueError("Choice finish_reason indicates an incomplete or failed result.")

    message = first_choice.get("message")
    if not isinstance(message, dict):
        raise ValueError("Invalid choice message structure.")

    _validate_status(message.get("status"))
    if _is_non_empty(message.get("error")):
        raise ValueError("Choice message contains an error.")
    if _is_non_empty(message.get("refusal")):
        raise ValueError("Choice message contains a refusal.")

    role = message.get("role")
    if role is not None:
        if not isinstance(role, str):
            raise ValueError("Choice message has an invalid role.")
        if role != "assistant":
            raise ValueError("Choice message is not an assistant reply.")

    if "content" not in message or message["content"] is None:
        raise ValueError("Choice message content is missing.")

    content = message["content"]
    if not isinstance(content, str):
        raise ValueError("Choice message content must be a string.")

    normalized = _normalize_newlines(content)
    if not normalized.strip():
        raise ValueError("Choice message content is empty.")
    return normalized


def extract_text(data: Dict[str, Any]) -> str:
    """Extract normalized final assistant reply text from a decoded JSON dictionary.

    Supported formats in precedence order:
    1. OpenAI Responses API output list (type=message -> content -> type=output_text -> text),
       joining multiple non-empty fragments in order with newline characters.
    2. Top-level output_text string.
    3. OpenAI Chat Completions choices[0].message.content string.

    Raises ValueError with static messages (never echoing input content) on failed,
    incomplete, or cancelled status, non-empty error, refusal, corrupted structure,
    or missing final text.
    """
    if not isinstance(data, dict):
        raise ValueError("Input payload must be a JSON object.")

    _validate_status(data.get("status"))
    if _is_non_empty(data.get("incomplete_details")):
        raise ValueError("Response is incomplete.")
    if _is_non_empty(data.get("error")):
        raise ValueError("Response contains an error.")
    if _is_non_empty(data.get("refusal")):
        raise ValueError("Response contains a refusal.")

    if "output" in data and data["output"] is not None:
        fragments = _extract_from_output(data["output"])
        if fragments:
            return "\n".join(fragments)

    if "output_text" in data and data["output_text"] is not None:
        top_text = _extract_from_top_level_output_text(data["output_text"])
        if top_text:
            return top_text

    if "choices" in data and data["choices"] is not None:
        return _extract_from_choices(data["choices"])

    raise ValueError("No final assistant text found in response.")
