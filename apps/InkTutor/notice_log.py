"""Pure in-memory notice log append utility."""

from typing import Dict, List, Optional, Tuple

_ALLOWED_KEYS = frozenset({"title", "body", "request_id"})


def _validate_existing_text(value: object, field_name: str) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError(f"existing item '{field_name}' must be a non-empty string")
    return value


def _normalize_new_text(value: object, field_name: str) -> str:
    if not isinstance(value, str):
        raise ValueError(f"{field_name} must be a non-empty string")
    normalized = value.strip()
    if not normalized:
        raise ValueError(f"{field_name} must be a non-empty string")
    return normalized


def _copy_and_validate_items(items: object) -> List[Dict[str, str]]:
    if not isinstance(items, list):
        raise ValueError("items must be a list")

    copied_items: List[Dict[str, str]] = []
    for index, item in enumerate(items):
        if not isinstance(item, dict):
            raise ValueError(f"item at index {index} must be a dict")
        if "title" not in item or "body" not in item:
            raise ValueError(
                f"item at index {index} must contain 'title' and 'body'"
            )
        extra_keys = set(item.keys()) - _ALLOWED_KEYS
        if extra_keys:
            raise ValueError(f"item at index {index} contains unsupported keys")

        copied_item: Dict[str, str] = {
            "title": _validate_existing_text(item["title"], "title"),
            "body": _validate_existing_text(item["body"], "body"),
        }
        if "request_id" in item:
            copied_item["request_id"] = _validate_existing_text(
                item["request_id"], "request_id"
            )
        copied_items.append(copied_item)

    return copied_items


def append_notice(
    items: List[Dict[str, str]],
    title: str,
    body: str,
    request_id: Optional[str] = None,
    limit: int = 12,
) -> Tuple[List[Dict[str, str]], bool]:
    """Append a notice to a chronological list without mutating inputs.

    Args:
        items: Existing notices ordered from oldest to newest.
        title: Title of the new notice (stripped; must be non-empty).
        body: Body of the new notice (stripped; must be non-empty).
        request_id: Optional deduplication ID (stripped; must be non-empty if given).
        limit: Maximum number of notices kept when added (positive int, excluding bool).

    Returns:
        A tuple (new_items, added_bool) with freshly created list and dict copies.

    Raises:
        ValueError: If any input argument or existing notice record is invalid.
    """
    if isinstance(limit, bool) or not isinstance(limit, int) or limit <= 0:
        raise ValueError("limit must be a positive integer")

    copied_items = _copy_and_validate_items(items)
    clean_title = _normalize_new_text(title, "title")
    clean_body = _normalize_new_text(body, "body")
    clean_request_id: Optional[str] = None
    if request_id is not None:
        clean_request_id = _normalize_new_text(request_id, "request_id")

    if clean_request_id is None:
        if copied_items:
            last_item = copied_items[-1]
            if (
                "request_id" not in last_item
                and last_item["title"] == clean_title
                and last_item["body"] == clean_body
            ):
                return copied_items, False
        new_notice: Dict[str, str] = {
            "title": clean_title,
            "body": clean_body,
        }
    else:
        for existing in copied_items:
            if existing.get("request_id") == clean_request_id:
                return copied_items, False
        new_notice = {
            "title": clean_title,
            "body": clean_body,
            "request_id": clean_request_id,
        }

    copied_items.append(new_notice)
    return copied_items[-limit:], True
