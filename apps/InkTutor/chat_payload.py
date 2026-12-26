from __future__ import annotations

import base64
import re

PNG_SIGNATURE = b"\x89PNG\r\n\x1a\n"
MAX_PNG_BYTES = 6_000_000

_MODEL_PATTERN = re.compile(r"[A-Za-z0-9._:-]{1,120}", re.ASCII)

__all__ = ["MAX_PNG_BYTES", "PNG_SIGNATURE", "build_chat", "parse_chat"]


def build_chat(model: str, prompt: str, png: bytes | None = None) -> dict:
    """Build an OpenAI Chat Completions compatible request payload."""
    if not isinstance(model, str):
        raise ValueError("Invalid model name")
    if _MODEL_PATTERN.fullmatch(model) is None or model.lower().startswith(("sk-", "aiza", "aq.", "bearer", "ya29.")):
        raise ValueError("Invalid model name")

    if not isinstance(prompt, str) or not prompt.strip():
        raise ValueError("Invalid prompt")

    content: list[dict[str, object]] = [{"type": "text", "text": prompt}]

    if png is not None:
        if not isinstance(png, bytes):
            raise ValueError("Invalid PNG image")
        if len(png) > MAX_PNG_BYTES or not png.startswith(PNG_SIGNATURE):
            raise ValueError("Invalid PNG image")
        encoded = base64.b64encode(png).decode("ascii")
        content.append(
            {
                "type": "image_url",
                "image_url": {"url": f"data:image/png;base64,{encoded}"},
            }
        )

    return {
        "model": model,
        "messages": [
            {
                "role": "user",
                "content": content,
            }
        ],
    }


def parse_chat(data: object) -> str:
    """Extract trimmed assistant text from an OpenAI-compatible chat response."""
    if not isinstance(data, dict):
        raise ValueError("Invalid response payload")

    if "error" in data and data["error"] is not None:
        raise ValueError("Response contains an error")

    if "choices" not in data:
        raise ValueError("Invalid choices field")

    choices = data["choices"]
    if not isinstance(choices, list) or len(choices) != 1:
        raise ValueError("Invalid choices field")

    choice = choices[0]
    if not isinstance(choice, dict):
        raise ValueError("Invalid choice entry")

    if "error" in choice and choice["error"] is not None:
        raise ValueError("Response contains an error")

    if "finish_reason" not in choice:
        raise ValueError("Response did not finish normally")

    finish_reason = choice["finish_reason"]
    if not isinstance(finish_reason, str) or finish_reason != "stop":
        raise ValueError("Response did not finish normally")

    if "message" not in choice or not isinstance(choice["message"], dict):
        raise ValueError("Invalid message object")

    message = choice["message"]

    if "role" not in message:
        raise ValueError("Invalid message role")

    role = message["role"]
    if not isinstance(role, str) or role != "assistant":
        raise ValueError("Invalid message role")

    if "refusal" in message and message["refusal"] is not None:
        raise ValueError("Refusal responses are not allowed")

    if "tool_calls" in message:
        tool_calls = message["tool_calls"]
        if tool_calls is not None and not (
            isinstance(tool_calls, list) and len(tool_calls) == 0
        ):
            raise ValueError("Tool call responses are not allowed")

    if "function_call" in message and message["function_call"] is not None:
        raise ValueError("Tool call responses are not allowed")

    if "content" not in message:
        raise ValueError("Invalid message content")

    content = message["content"]
    if not isinstance(content, str):
        raise ValueError("Invalid message content")

    cleaned = content.strip()
    if not cleaned:
        raise ValueError("Invalid message content")

    return cleaned
