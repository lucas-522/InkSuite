"""Unit tests for answer_text.extract_text using fictional weather examples."""

import unittest

from answer_text import extract_text


class TestExtractTextResponsesAPI(unittest.TestCase):
    """Tests for OpenAI Responses API output normalization."""

    def test_single_output_text(self) -> None:
        payload = {
            "id": "resp_weather_001",
            "status": "completed",
            "error": None,
            "incomplete_details": None,
            "output": [
                {
                    "id": "msg_001",
                    "type": "message",
                    "status": "completed",
                    "role": "assistant",
                    "content": [
                        {
                            "type": "output_text",
                            "text": "云岚市今日晴朗，最高气温 25°C，东南微风。",
                        }
                    ],
                }
            ],
        }
        self.assertEqual(
            extract_text(payload),
            "云岚市今日晴朗，最高气温 25°C，东南微风。",
        )

    def test_multiple_fragments_and_messages_joined_in_order(self) -> None:
        payload = {
            "status": "completed",
            "output": [
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [
                        {"type": "output_text", "text": "晴风港上午多云，气温 21°C。"},
                        {"type": "output_text", "text": ""},
                        {"type": "output_text", "text": "   \n\t  "},
                        {"type": "output_text", "text": "午后转晴，海风 3 级。"},
                    ],
                },
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [
                        {"type": "output_text", "text": "夜间最低气温 16°C，建议带薄外套。"}
                    ],
                },
            ],
        }
        self.assertEqual(
            extract_text(payload),
            "晴风港上午多云，气温 21°C。\n午后转晴，海风 3 级。\n夜间最低气温 16°C，建议带薄外套。",
        )

    def test_ignores_reasoning_tool_and_non_assistant_items(self) -> None:
        payload = {
            "status": "completed",
            "output": [
                {
                    "type": "reasoning",
                    "summary": [{"type": "summary_text", "text": "内部推理：先核对气压与湿度。"}],
                },
                {
                    "type": "function_call",
                    "name": "get_fictional_weather",
                    "arguments": '{"city": "微雨镇"}',
                },
                {
                    "type": "function_call_output",
                    "output": '{"condition": "小雨", "temp_c": 18}',
                },
                {
                    "type": "message",
                    "role": "tool",
                    "content": [{"type": "output_text", "text": "不应返回的工具消息"}],
                },
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [
                        {"type": "summary_text", "text": "忽略非 output_text 片段"},
                        {"type": "output_text", "text": "微雨镇今日小雨，气温 18°C，出行请带伞。"},
                    ],
                },
            ],
        }
        self.assertEqual(
            extract_text(payload),
            "微雨镇今日小雨，气温 18°C，出行请带伞。",
        )

    def test_preserves_latex_internal_newlines(self) -> None:
        latex_block = "\n".join(
            [
                "$$",
                r"\begin{aligned}",
                r"T_{\max} &= 26^\circ\text{C} \\",
                r"T_{\min} &= 18^\circ\text{C} \\",
                r"\Delta T &= 8^\circ\text{C}",
                r"\end{aligned}",
                "$$",
            ]
        )
        payload = {
            "output": [
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [
                        {"type": "output_text", "text": latex_block.replace("\n", "\r\n")},
                        {"type": "output_text", "text": "星雾谷昼夜温差较大，请注意添衣。"},
                    ],
                }
            ]
        }
        self.assertEqual(
            extract_text(payload),
            latex_block + "\n星雾谷昼夜温差较大，请注意添衣。",
        )

    def test_message_without_role_and_empty_error_allowed(self) -> None:
        payload = {
            "status": "completed",
            "error": {},
            "refusal": "",
            "output": [
                {
                    "type": "message",
                    "content": [{"type": "output_text", "text": "银湖城晴间多云，22°C。"}],
                }
            ],
        }
        self.assertEqual(extract_text(payload), "银湖城晴间多云，22°C。")


class TestExtractTextChatCompletionsAndTopLevel(unittest.TestCase):
    """Tests for Chat Completions and top-level output_text formats."""

    def test_chat_completions_normal_ignores_reasoning_and_extra_choices(self) -> None:
        payload = {
            "id": "chatcmpl_weather_001",
            "choices": [
                {
                    "index": 0,
                    "finish_reason": "stop",
                    "message": {
                        "role": "assistant",
                        "content": "青林镇今日多云转晴，气温 23°C。",
                        "refusal": None,
                        "reasoning_content": "先分析云量变化再作答",
                    },
                },
                {
                    "index": 1,
                    "message": {
                        "role": "assistant",
                        "content": "候选二不应被选用。",
                    },
                },
            ],
        }
        self.assertEqual(
            extract_text(payload),
            "青林镇今日多云转晴，气温 23°C。",
        )

    def test_chat_completions_preserves_latex_internal_newlines(self) -> None:
        latex_reply = "\n".join(
            [
                "云岚市露点估算：",
                "$$",
                r"\begin{aligned}",
                r"T &= 24^\circ\text{C} \\",
                r"RH &= 60\%",
                r"\end{aligned}",
                "$$",
            ]
        )
        payload = {
            "choices": [
                {
                    "message": {
                        "role": "assistant",
                        "content": latex_reply,
                    }
                }
            ]
        }
        self.assertEqual(extract_text(payload), latex_reply)

    def test_top_level_output_text(self) -> None:
        payload = {"output_text": "晨曦岛今日晴朗，海面能见度良好，气温 24°C。"}
        self.assertEqual(
            extract_text(payload),
            "晨曦岛今日晴朗，海面能见度良好，气温 24°C。",
        )

    def test_top_level_output_text_preserves_latex_newlines(self) -> None:
        latex_text = "\n".join(
            [
                "$$",
                r"\begin{cases}",
                r"24^\circ\text{C}, & \text{白天} \\",
                r"15^\circ\text{C}, & \text{夜间}",
                r"\end{cases}",
                "$$",
            ]
        )
        self.assertEqual(extract_text({"output_text": latex_text}), latex_text)


class TestExtractTextPriority(unittest.TestCase):
    """Tests for precedence between Responses output, top-level output_text, and choices."""

    def test_output_takes_priority_over_top_level_output_text(self) -> None:
        payload = {
            "output": [
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [{"type": "output_text", "text": "来自 output 的云岚市预报"}],
                }
            ],
            "output_text": "来自顶层 output_text 的备用预报",
        }
        self.assertEqual(extract_text(payload), "来自 output 的云岚市预报")

    def test_output_takes_priority_over_choices(self) -> None:
        payload = {
            "output": [
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [{"type": "output_text", "text": "来自 output 的晴风港预报"}],
                }
            ],
            "choices": [
                {"message": {"role": "assistant", "content": "来自 choices 的晴风港预报"}}
            ],
        }
        self.assertEqual(extract_text(payload), "来自 output 的晴风港预报")

    def test_top_level_output_text_takes_priority_over_choices(self) -> None:
        payload = {
            "output_text": "来自顶层 output_text 的微雨镇预报",
            "choices": [
                {"message": {"role": "assistant", "content": "来自 choices 的微雨镇预报"}}
            ],
        }
        self.assertEqual(extract_text(payload), "来自顶层 output_text 的微雨镇预报")

    def test_falls_back_to_top_level_output_text_when_output_empty_or_none(self) -> None:
        for output_value in (None, []):
            with self.subTest(output=output_value):
                payload = {
                    "output": output_value,
                    "output_text": "星雾谷晚间晴朗，气温 14°C。",
                }
                self.assertEqual(extract_text(payload), "星雾谷晚间晴朗，气温 14°C。")

    def test_refusal_in_output_is_not_bypassed_by_other_fields(self) -> None:
        payload = {
            "output": [
                {
                    "type": "message",
                    "role": "assistant",
                    "content": [{"type": "refusal", "refusal": "WEATHER_REFUSAL_SECRET_01"}],
                }
            ],
            "output_text": "备用晴天文本",
            "choices": [{"message": {"role": "assistant", "content": "备用对话文本"}}],
        }
        with self.assertRaises(ValueError) as ctx:
            extract_text(payload)
        self.assertNotIn("WEATHER_REFUSAL_SECRET_01", str(ctx.exception))


class TestExtractTextEmptyAndErrors(unittest.TestCase):
    """Tests for empty values, error statuses, refusals, corruption, and non-echoing errors."""

    def test_empty_or_missing_text_raises_value_error(self) -> None:
        cases = [
            {},
            {"output": []},
            {"output": [{"type": "reasoning", "summary": [{"type": "summary_text", "text": "推理"}]}]},
            {"output": [{"type": "function_call", "name": "get_weather", "arguments": "{}"}]},
            {
                "output": [
                    {
                        "type": "message",
                        "role": "assistant",
                        "content": [{"type": "output_text", "text": "   \n\t  "}],
                    }
                ]
            },
            {"output_text": ""},
            {"output_text": "   \n  "},
            {"output_text": None},
            {"choices": []},
            {"choices": [{"message": {"role": "assistant", "content": None}}]},
            {"choices": [{"message": {"role": "assistant", "content": "   "}}]},
            {
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": None,
                            "reasoning_content": "仅包含思考内容",
                        }
                    }
                ]
            },
            {
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": None,
                            "tool_calls": [{"id": "call_weather_1", "type": "function"}],
                        }
                    }
                ]
            },
        ]
        for payload in cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    extract_text(payload)

    def test_failed_incomplete_cancelled_statuses_raise_and_do_not_echo(self) -> None:
        sentinel = "SENTINEL_WEATHER_DETAIL_801"
        cases = [
            {"status": "failed", "output_text": sentinel},
            {"status": "incomplete", "output_text": sentinel},
            {"status": "cancelled", "output_text": sentinel},
            {"status": "FAILED", "output_text": sentinel},
            {"status": "Cancelled", "output_text": sentinel},
            {"incomplete_details": {"reason": sentinel}, "output_text": "云岚市晴"},
            {
                "output": [
                    {
                        "type": "message",
                        "role": "assistant",
                        "status": "completed",
                        "content": [{"type": "output_text", "text": "前半段天气"}],
                    },
                    {
                        "type": "message",
                        "role": "assistant",
                        "status": "incomplete",
                        "content": [{"type": "output_text", "text": sentinel}],
                    },
                ]
            },
            {
                "choices": [
                    {
                        "finish_reason": "cancelled",
                        "message": {"role": "assistant", "content": sentinel},
                    }
                ]
            },
        ]
        for payload in cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError) as ctx:
                    extract_text(payload)
                self.assertNotIn(sentinel, str(ctx.exception))

    def test_non_empty_error_raises_and_does_not_echo(self) -> None:
        sentinel = "SENTINEL_WEATHER_ERR_902"
        cases = [
            {"error": sentinel, "output_text": "云岚市晴"},
            {"error": {"code": "weather_err", "message": sentinel}, "output_text": "云岚市晴"},
            {"error": [sentinel], "output_text": "云岚市晴"},
            {"error": True, "output_text": "云岚市晴"},
            {
                "output": [
                    {"type": "error", "message": sentinel},
                    {
                        "type": "message",
                        "content": [{"type": "output_text", "text": "云岚市晴"}],
                    },
                ]
            },
            {
                "choices": [
                    {
                        "error": {"message": sentinel},
                        "message": {"role": "assistant", "content": "云岚市晴"},
                    }
                ]
            },
        ]
        for payload in cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError) as ctx:
                    extract_text(payload)
                self.assertNotIn(sentinel, str(ctx.exception))

    def test_refusal_cases_raise_and_do_not_echo(self) -> None:
        sentinel = "SENTINEL_WEATHER_REFUSAL_703"
        cases = [
            {"refusal": sentinel, "output_text": "云岚市晴"},
            {"output": [{"type": "refusal", "text": sentinel}]},
            {
                "output": [
                    {
                        "type": "message",
                        "role": "assistant",
                        "content": [
                            {"type": "output_text", "text": "云岚市晴"},
                            {"type": "refusal", "refusal": sentinel},
                        ],
                    }
                ]
            },
            {
                "output": [
                    {
                        "type": "message",
                        "role": "assistant",
                        "content": [{"type": "refusal", "refusal": ""}],
                    }
                ]
            },
            {
                "choices": [
                    {
                        "message": {
                            "role": "assistant",
                            "content": "云岚市晴",
                            "refusal": sentinel,
                        }
                    }
                ]
            },
        ]
        for payload in cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError) as ctx:
                    extract_text(payload)
                self.assertNotIn(sentinel, str(ctx.exception))

    def test_corrupted_structures_raise_and_do_not_echo(self) -> None:
        sentinel = "SENTINEL_CORRUPT_604"
        cases = [
            None,
            [],
            sentinel,
            42,
            True,
            {"status": [sentinel], "output_text": "云岚市晴"},
            {"output": sentinel},
            {"output": [sentinel]},
            {"output": [{"content": []}]},
            {"output": [{"type": 123, "content": []}]},
            {"output": [{"type": "message", "content": sentinel}]},
            {"output": [{"type": "message", "content": [sentinel]}]},
            {"output": [{"type": "message", "content": [{"text": sentinel}]}]},
            {"output": [{"type": "message", "content": [{"type": "output_text"}]}]},
            {"output": [{"type": "message", "content": [{"type": "output_text", "text": None}]}]},
            {"output": [{"type": "message", "content": [{"type": "output_text", "text": [sentinel]}]}]},
            {"output_text": [sentinel]},
            {"choices": sentinel},
            {"choices": [sentinel]},
            {"choices": [{"message": sentinel}]},
            {"choices": [{"message": {"role": "assistant", "content": [sentinel]}}]},
            {"choices": [{"message": {"role": "tool", "content": sentinel}}]},
            {"choices": [{"message": {"role": 99, "content": sentinel}}]},
        ]
        for payload in cases:
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError) as ctx:
                    extract_text(payload)  # type: ignore[arg-type]
                self.assertNotIn(sentinel, str(ctx.exception))


if __name__ == "__main__":
    unittest.main()
