from __future__ import annotations

import base64
import unittest

from chat_payload import MAX_PNG_BYTES, PNG_SIGNATURE, build_chat, parse_chat


def _make_response(
    content: object = "Example answer",
    finish_reason: object = "stop",
    role: object = "assistant",
    **message_extra: object,
) -> dict:
    message: dict[str, object] = {"role": role, "content": content}
    message.update(message_extra)
    return {
        "choices": [
            {
                "index": 0,
                "finish_reason": finish_reason,
                "message": message,
            }
        ]
    }


class TestBuildChat(unittest.TestCase):
    def test_text_only_payload_no_extra_params(self) -> None:
        payload = build_chat("demo-model.v1:2026_a", "Compute 2 + 2.", None)
        self.assertEqual(
            payload,
            {
                "model": "demo-model.v1:2026_a",
                "messages": [
                    {
                        "role": "user",
                        "content": [{"type": "text", "text": "Compute 2 + 2."}],
                    }
                ],
            },
        )
        self.assertEqual(set(payload.keys()), {"model", "messages"})

        payload_default = build_chat("demo-model", "Hello")
        self.assertEqual(payload_default["messages"][0]["content"], [{"type": "text", "text": "Hello"}])

    def test_text_and_png_payload(self) -> None:
        png_bytes = PNG_SIGNATURE + b"\x00\x00\x00\x0dIHDR"
        payload = build_chat("vision-demo:1", "Describe this diagram.", png_bytes)
        self.assertEqual(set(payload.keys()), {"model", "messages"})
        self.assertEqual(len(payload["messages"]), 1)
        msg = payload["messages"][0]
        self.assertEqual(msg["role"], "user")
        content = msg["content"]
        self.assertEqual(len(content), 2)
        self.assertEqual(content[0], {"type": "text", "text": "Describe this diagram."})

        image_block = content[1]
        self.assertEqual(set(image_block.keys()), {"type", "image_url"})
        self.assertEqual(image_block["type"], "image_url")
        self.assertEqual(set(image_block["image_url"].keys()), {"url"})
        url = image_block["image_url"]["url"]
        prefix = "data:image/png;base64,"
        self.assertTrue(url.startswith(prefix))
        self.assertEqual(base64.b64decode(url[len(prefix):]), png_bytes)

    def test_valid_model_name_boundaries(self) -> None:
        valid_models = [
            "a",
            "m" * 120,
            "AZaz09._:-",
            "sk",
            "sk_model",
            "ask-model",
            "prefix-sk-1",
        ]
        for model in valid_models:
            with self.subTest(model=model):
                result = build_chat(model, "hello", None)
                self.assertEqual(result["model"], model)

    def test_invalid_model_names(self) -> None:
        invalid_models: list[object] = [
            "",
            "m" * 121,
            "bad model",
            " demo",
            "demo\n",
            "org/model",
            "model@1",
            "\u6a21\u578b",
            "model-\uff11",
            "sk-",
            "sk-example-12345",
            "SK-EXAMPLE",
            "Sk-test",
            "sK-test",
            None,
            123,
            b"demo-model",
            ["demo-model"],
        ]
        for model in invalid_models:
            with self.subTest(model=model):
                with self.assertRaises(ValueError):
                    build_chat(model, "hello", None)  # type: ignore[arg-type]

    def test_invalid_prompts(self) -> None:
        invalid_prompts: list[object] = [
            "",
            " ",
            "   \t\r\n  ",
            "\u3000\u00a0",
            None,
            42,
            b"hello",
            ["hello"],
            {"text": "hello"},
        ]
        for prompt in invalid_prompts:
            with self.subTest(prompt=prompt):
                with self.assertRaises(ValueError):
                    build_chat("demo-model", prompt, None)  # type: ignore[arg-type]

    def test_prompt_preserves_formula_text(self) -> None:
        prompt = r"  Evaluate $\int_0^1 x^2 \, dx$  "
        payload = build_chat("math-demo", prompt, None)
        self.assertEqual(payload["messages"][0]["content"][0]["text"], prompt)

    def test_png_boundaries_and_invalid_values(self) -> None:
        minimal_payload = build_chat("demo-model", "min png", PNG_SIGNATURE)
        self.assertEqual(
            minimal_payload["messages"][0]["content"][1]["image_url"]["url"],
            "data:image/png;base64,iVBORw0KGgo=",
        )

        max_png = PNG_SIGNATURE + (b"\x00" * (MAX_PNG_BYTES - len(PNG_SIGNATURE)))
        max_payload = build_chat("demo-model", "max png", max_png)
        url = max_payload["messages"][0]["content"][1]["image_url"]["url"]
        decoded = base64.b64decode(url.split(",", 1)[1])
        self.assertEqual(len(decoded), MAX_PNG_BYTES)
        self.assertTrue(decoded.startswith(PNG_SIGNATURE))

        oversized_png = PNG_SIGNATURE + (b"\x00" * (MAX_PNG_BYTES - len(PNG_SIGNATURE) + 1))
        invalid_pngs: list[object] = [
            b"",
            PNG_SIGNATURE[:-1],
            b"\x88PNG\r\n\x1a\n",
            b"\xff\xd8\xff\xe0\x00\x10JFIF",
            oversized_png,
            bytearray(PNG_SIGNATURE),
            memoryview(PNG_SIGNATURE),
            "iVBORw0KGgo=",
            123,
            [],
        ]
        for png in invalid_pngs:
            with self.subTest(png_type=type(png).__name__):
                with self.assertRaises(ValueError):
                    build_chat("demo-model", "img", png)  # type: ignore[arg-type]

    def test_build_chat_errors_do_not_echo_input(self) -> None:
        cases: list[tuple[str, tuple[object, object, object]]] = [
            ("SENTINEL_KEY_ALPHA", ("sk-SENTINEL_KEY_ALPHA", "ok", None)),
            ("SENTINEL_MODEL_BETA", ("bad/SENTINEL_MODEL_BETA", "ok", None)),
            ("SENTINEL_PROMPT_GAMMA", ("demo-model", {"raw": "SENTINEL_PROMPT_GAMMA"}, None)),
            ("SENTINEL_PNG_DELTA", ("demo-model", "ok", b"NOTPNG_SENTINEL_PNG_DELTA")),
        ]
        for sentinel, args in cases:
            with self.subTest(sentinel=sentinel):
                with self.assertRaises(ValueError) as ctx:
                    build_chat(*args)  # type: ignore[arg-type]
                self.assertNotIn(sentinel, str(ctx.exception))


class TestParseChat(unittest.TestCase):
    def test_normal_minimal_and_full_responses(self) -> None:
        self.assertEqual(parse_chat(_make_response("Hello world")), "Hello world")

        full_response = {
            "id": "chatcmpl-demo-001",
            "object": "chat.completion",
            "created": 1700000000,
            "model": "demo-model",
            "error": None,
            "usage": {"prompt_tokens": 10, "completion_tokens": 5, "total_tokens": 15},
            "choices": [
                {
                    "index": 0,
                    "logprobs": None,
                    "finish_reason": "stop",
                    "message": {
                        "role": "assistant",
                        "content": "  Ready.  ",
                        "refusal": None,
                        "tool_calls": None,
                    },
                }
            ],
        }
        self.assertEqual(parse_chat(full_response), "Ready.")
        self.assertEqual(parse_chat(_make_response("Ok", tool_calls=[])), "Ok")

    def test_trims_outer_whitespace_and_preserves_internal_formulas(self) -> None:
        raw = (
            "\n\t  $$\\int_0^1 x^2 \\, dx = \\frac{1}{3}$$\n\n"
            "Given $a = 3$ and $b = 4$, we obtain $\\sqrt{a^2 + b^2} = 5$.  \r\n"
        )
        expected = (
            "$$\\int_0^1 x^2 \\, dx = \\frac{1}{3}$$\n\n"
            "Given $a = 3$ and $b = 4$, we obtain $\\sqrt{a^2 + b^2} = 5$."
        )
        self.assertEqual(parse_chat(_make_response(raw)), expected)

    def test_never_returns_reasoning_fields(self) -> None:
        with_answer = _make_response(
            "  $x = 42$  ",
            reasoning_content="Hidden scratchpad step 1 + step 2.",
            reasoning="Another internal thought.",
            thinking="Private chain of thought.",
        )
        parsed = parse_chat(with_answer)
        self.assertEqual(parsed, "$x = 42$")
        self.assertNotIn("Hidden", parsed)
        self.assertNotIn("internal", parsed)

        reasoning_only_cases = [
            _make_response("", reasoning_content="Only reasoning text."),
            _make_response("   \n", reasoning="Only reasoning text."),
            _make_response(None, reasoning_content="Only reasoning text."),
            {
                "choices": [
                    {
                        "finish_reason": "stop",
                        "message": {
                            "role": "assistant",
                            "reasoning_content": "SECRET_REASONING_ONLY",
                        },
                    }
                ]
            },
        ]
        for payload in reasoning_only_cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError) as ctx:
                    parse_chat(payload)
                self.assertNotIn("SECRET_REASONING_ONLY", str(ctx.exception))
                self.assertNotIn("Only reasoning text.", str(ctx.exception))

    def test_rejects_error_payloads(self) -> None:
        error_payloads = [
            {"error": {"message": "Quota exceeded", "type": "rate_limit_error"}},
            {"error": "upstream_failure", "choices": _make_response("ok")["choices"]},
            {"error": {}, "choices": _make_response("ok")["choices"]},
            {"error": "", "choices": _make_response("ok")["choices"]},
            {"error": True, "choices": _make_response("ok")["choices"]},
            {"error": 500, "choices": _make_response("ok")["choices"]},
            {
                "choices": [
                    {
                        "finish_reason": "stop",
                        "error": {"message": "provider error"},
                        "message": {"role": "assistant", "content": "ok"},
                    }
                ]
            },
        ]
        for payload in error_payloads:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    parse_chat(payload)

    def test_rejects_invalid_choices(self) -> None:
        one_choice = _make_response("ok")["choices"][0]
        invalid_payloads: list[object] = [
            {},
            {"choices": None},
            {"choices": ()},
            {"choices": {}},
            {"choices": []},
            {"choices": [one_choice, one_choice]},
            {"choices": [None]},
            {"choices": ["not-a-dict"]},
        ]
        for payload in invalid_payloads:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    parse_chat(payload)

    def test_rejects_non_stop_finish_reason(self) -> None:
        bad_reasons: list[object] = [
            None,
            "",
            "length",
            "content_filter",
            "tool_calls",
            "function_call",
            "STOP",
            "stop ",
            1,
        ]
        for reason in bad_reasons:
            with self.subTest(reason=reason):
                with self.assertRaises(ValueError):
                    parse_chat(_make_response("ok", finish_reason=reason))

        missing_reason = {"choices": [{"message": {"role": "assistant", "content": "ok"}}]}
        with self.assertRaises(ValueError):
            parse_chat(missing_reason)

    def test_rejects_invalid_message_and_role(self) -> None:
        invalid_payloads = [
            {"choices": [{"finish_reason": "stop"}]},
            {"choices": [{"finish_reason": "stop", "message": None}]},
            {"choices": [{"finish_reason": "stop", "message": "ok"}]},
            {
                "choices": [
                    {
                        "finish_reason": "stop",
                        "delta": {"role": "assistant", "content": "ok"},
                    }
                ]
            },
            {"choices": [{"finish_reason": "stop", "message": {"content": "ok"}}]},
            _make_response("ok", role="user"),
            _make_response("ok", role="system"),
            _make_response("ok", role="tool"),
            _make_response("ok", role="ASSISTANT"),
            _make_response("ok", role=None),
        ]
        for payload in invalid_payloads:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    parse_chat(payload)

    def test_rejects_refusal(self) -> None:
        for refusal in ("I cannot assist with that.", " ", "", True, {"reason": "policy"}):
            with self.subTest(refusal=refusal):
                with self.assertRaises(ValueError):
                    parse_chat(_make_response("Fallback text", refusal=refusal))

    def test_rejects_tool_and_function_calls(self) -> None:
        tool_call = [
            {
                "id": "call_demo_1",
                "type": "function",
                "function": {"name": "calc", "arguments": "{\"x\": 1}"},
            }
        ]
        invalid_payloads = [
            _make_response("Calling tool", tool_calls=tool_call),
            _make_response("Calling tool", tool_calls={"name": "calc"}),
            _make_response("Calling tool", tool_calls="calc"),
            _make_response("Calling tool", tool_calls=True),
            _make_response("Calling fn", function_call={"name": "calc", "arguments": "{}"}),
            _make_response("Calling fn", function_call=""),
            _make_response("Calling fn", function_call=True),
        ]
        for payload in invalid_payloads:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    parse_chat(payload)

    def test_rejects_invalid_content(self) -> None:
        missing_content = {"choices": [{"finish_reason": "stop", "message": {"role": "assistant"}}]}
        with self.assertRaises(ValueError):
            parse_chat(missing_content)

        invalid_contents: list[object] = [
            None,
            "",
            "   \t\r\n\u3000",
            [{"type": "text", "text": "hello"}],
            {"text": "hello"},
            123,
            True,
            b"hello",
        ]
        for content in invalid_contents:
            with self.subTest(content=content):
                with self.assertRaises(ValueError):
                    parse_chat(_make_response(content))

    def test_rejects_non_dict_top_level(self) -> None:
        for value in (None, "text", 123, 3.14, True, [], b"{}", object()):
            with self.subTest(value_type=type(value).__name__):
                with self.assertRaises(ValueError):
                    parse_chat(value)

    def test_parse_chat_errors_do_not_echo_input(self) -> None:
        cases: list[tuple[str, object]] = [
            ("SENTINEL_TOP", "SENTINEL_TOP"),
            ("SENTINEL_ERR", {"error": {"message": "SENTINEL_ERR"}}),
            ("SENTINEL_REASON", _make_response("ok", finish_reason="SENTINEL_REASON")),
            ("SENTINEL_ROLE", _make_response("ok", role="SENTINEL_ROLE")),
            ("SENTINEL_REFUSAL", _make_response("ok", refusal="SENTINEL_REFUSAL")),
            ("SENTINEL_TOOL", _make_response("ok", tool_calls=[{"name": "SENTINEL_TOOL"}])),
            ("SENTINEL_CONTENT", _make_response(["SENTINEL_CONTENT"])),
        ]
        for sentinel, payload in cases:
            with self.subTest(sentinel=sentinel):
                with self.assertRaises(ValueError) as ctx:
                    parse_chat(payload)
                self.assertNotIn(sentinel, str(ctx.exception))


if __name__ == "__main__":
    unittest.main()
