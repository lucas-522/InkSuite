"""Offline unit tests for stream_result.extract_result."""

from __future__ import annotations

import json
import unittest

from stream_result import MAX_INPUT_BYTES, MAX_RESPONSE_CHARS, extract_result


def _jsonl(*items: object) -> bytes:
    return ("\n".join(json.dumps(item, ensure_ascii=False) for item in items) + "\n").encode("utf-8")


class TestExtractResultNormal(unittest.TestCase):
    def test_single_terminal_event_strips_outer_whitespace(self) -> None:
        payload = _jsonl(
            {
                "event": "result",
                "result": {"status": "SUCCESS", "response": "  \n\t answer \t\n  "},
            }
        )
        self.assertEqual(extract_result(payload, 0), "answer")

    def test_ignores_blank_lines_and_non_terminal_text(self) -> None:
        lines = [
            "",
            "   \t  ",
            json.dumps({"event": "init", "session": "demo-001", "response": "not final"}),
            json.dumps({"event": "delta", "text": "partial draft"}, ensure_ascii=False),
            json.dumps({"event": "message", "content": "intermediate", "error": "transient"}),
            json.dumps({"note": "aux metadata without event key", "text": "ignored"}),
            "",
            json.dumps(
                {
                    "event": "result",
                    "duration_ms": 42,
                    "result": {
                        "status": "SUCCESS",
                        "response": "  final answer  ",
                        "usage": {"tokens": 15},
                    },
                }
            ),
            "  ",
            "",
        ]
        payload = "\r\n".join(lines).encode("utf-8")
        self.assertEqual(extract_result(payload, 0), "final answer")

    def test_preserves_formulas_and_internal_newlines(self) -> None:
        formula = "Result:\n$$\\int_0^1 x^2\\,dx = \\frac{1}{3}$$\n  - step 1: $a^2 + b^2 = c^2$\n  - step 2"
        payload = _jsonl(
            {
                "event": "result",
                "result": {"status": "SUCCESS", "response": f"\n  {formula}  \n"},
            }
        )
        self.assertEqual(extract_result(payload, 0), formula)

    def test_allows_empty_error_values(self) -> None:
        for empty_err in (None, "", "   \t", {}, []):
            with self.subTest(empty_err=empty_err):
                payload = _jsonl(
                    {
                        "event": "result",
                        "error": empty_err,
                        "result": {
                            "status": "SUCCESS",
                            "response": "ok",
                            "error": empty_err,
                        },
                    }
                )
                self.assertEqual(extract_result(payload, 0), "ok")

    def test_no_trailing_newline_and_unicode_line_separator_in_response(self) -> None:
        body = "alpha" + chr(0x2028) + "beta" + chr(0x2029) + "gamma"
        payload = json.dumps(
            {"event": "result", "result": {"status": "SUCCESS", "response": body}},
            ensure_ascii=False,
        ).encode("utf-8")
        self.assertEqual(extract_result(payload, 0), body)


class TestExtractResultBoundaries(unittest.TestCase):
    def test_response_exact_max_chars_ascii_and_unicode(self) -> None:
        for ch in ("x", "\u2211"):
            with self.subTest(char=ch):
                exact_body = ch * MAX_RESPONSE_CHARS
                payload = _jsonl(
                    {
                        "event": "result",
                        "result": {"status": "SUCCESS", "response": f"  {exact_body}  "},
                    }
                )
                self.assertEqual(extract_result(payload, 0), exact_body)

    def test_response_over_max_chars_raises(self) -> None:
        too_long = "x" * (MAX_RESPONSE_CHARS + 1)
        payload = _jsonl(
            {"event": "result", "result": {"status": "SUCCESS", "response": too_long}}
        )
        with self.assertRaises(ValueError):
            extract_result(payload, 0)

    def test_payload_exact_2_mib_succeeds(self) -> None:
        tail = _jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok"}})
        pad_len = MAX_INPUT_BYTES - len(tail)
        self.assertGreater(pad_len, 1)
        payload = (b" " * (pad_len - 1)) + b"\n" + tail
        self.assertEqual(len(payload), MAX_INPUT_BYTES)
        self.assertEqual(extract_result(payload, 0), "ok")

    def test_payload_over_2_mib_raises(self) -> None:
        tail = _jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok"}})
        pad_len = MAX_INPUT_BYTES - len(tail)
        payload = (b" " * pad_len) + b"\n" + tail
        self.assertEqual(len(payload), MAX_INPUT_BYTES + 1)
        with self.assertRaises(ValueError):
            extract_result(payload, 0)


class TestExtractResultErrors(unittest.TestCase):
    def test_exit_code_validation(self) -> None:
        valid_payload = _jsonl(
            {"event": "result", "result": {"status": "SUCCESS", "response": "ok"}}
        )
        for bad_code in (1, -1, 127, False, True, "0", 0.0, None):
            with self.subTest(bad_code=bad_code):
                with self.assertRaises(ValueError):
                    extract_result(valid_payload, bad_code)  # type: ignore[arg-type]

    def test_data_type_validation(self) -> None:
        valid_bytes = _jsonl(
            {"event": "result", "result": {"status": "SUCCESS", "response": "ok"}}
        )
        for bad_data in (valid_bytes.decode("utf-8"), bytearray(valid_bytes), memoryview(valid_bytes), None, 123):
            with self.subTest(bad_type=type(bad_data).__name__):
                with self.assertRaises(ValueError):
                    extract_result(bad_data, 0)  # type: ignore[arg-type]

    def test_invalid_utf8_and_bom_and_nbsp_line(self) -> None:
        valid_tail = _jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok"}})
        for bad_payload in (
            b"\xff\xfe" + valid_tail,
            b"\xe2\x82" + valid_tail,
            b"\xef\xbb\xbf" + valid_tail,
            b"\xc2\xa0\n" + valid_tail,
        ):
            with self.subTest(bad_payload=bad_payload[:8]):
                with self.assertRaises(ValueError):
                    extract_result(bad_payload, 0)

    def test_empty_or_missing_terminal_event(self) -> None:
        for payload in (
            b"",
            b"\n  \r\n\t\n",
            _jsonl({"event": "init"}, {"event": "delta", "text": "draft"}),
            _jsonl({"result": {"status": "SUCCESS", "response": "missing event key"}}),
        ):
            with self.subTest(payload=payload):
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

    def test_malformed_json_and_non_object_lines(self) -> None:
        valid_tail = _jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok"}})
        deep_nested = (b'{"a":' * 2000) + b"1" + (b"}" * 2000) + b"\n"
        cases = [
            b"{not valid json}\n" + valid_tail,
            b'{"event":"init"}\r{"event":"result","result":{"status":"SUCCESS","response":"ok"}}',
            b'{"event":"init","x":NaN}\n' + valid_tail,
            b'{"event":"init","x":Infinity}\n' + valid_tail,
            b'{"event":"init","event":"result","result":{"status":"SUCCESS","response":"ok"}}\n',
            b'[1, 2, 3]\n' + valid_tail,
            b'"plain string"\n' + valid_tail,
            b"123\n" + valid_tail,
            b"null\n" + valid_tail,
            deep_nested + valid_tail,
        ]
        for payload in cases:
            with self.subTest(sample=payload[:40]):
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

    def test_invalid_event_field_types(self) -> None:
        valid_tail = _jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok"}})
        for bad_event in (None, 123, True, [], {}, "", "   "):
            with self.subTest(bad_event=bad_event):
                payload = _jsonl({"event": bad_event}) + valid_tail
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

    def test_duplicate_or_non_final_terminal_event(self) -> None:
        res1 = {"event": "result", "result": {"status": "SUCCESS", "response": "first"}}
        res2 = {"event": "result", "result": {"status": "SUCCESS", "response": "second"}}
        cases = [
            _jsonl(res1, res2),
            _jsonl({"event": "result", "result": {"status": "FAILED", "response": "x"}}, res2),
            _jsonl(res1, {"event": "log", "text": "trailing"}),
            _jsonl(res1, {"trailing": True}),
            _jsonl(res1) + b"corrupted trailing line\n",
        ]
        for payload in cases:
            with self.subTest(sample=payload[:50]):
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

    def test_missing_fields_and_abnormal_types_in_terminal_event(self) -> None:
        cases = [
            {"event": "result"},
            {"event": "result", "result": None},
            {"event": "result", "result": "not a dict"},
            {"event": "result", "result": []},
            {"event": "result", "result": {"response": "ok"}},
            {"event": "result", "result": {"status": "SUCCESS"}},
            {"event": "result", "result": {"status": "FAILED", "response": "ok"}},
            {"event": "result", "result": {"status": "success", "response": "ok"}},
            {"event": "result", "result": {"status": True, "response": "ok"}},
            {"event": "result", "result": {"status": "SUCCESS", "response": None}},
            {"event": "result", "result": {"status": "SUCCESS", "response": 42}},
            {"event": "result", "result": {"status": "SUCCESS", "response": ["ok"]}},
            {"event": "result", "result": {"status": "SUCCESS", "response": ""}},
            {"event": "result", "result": {"status": "SUCCESS", "response": "   \n\t  "}},
        ]
        for obj in cases:
            with self.subTest(obj=obj):
                with self.assertRaises(ValueError):
                    extract_result(_jsonl(obj), 0)

    def test_non_empty_error_rejected(self) -> None:
        bad_errors: list[object] = [
            "timeout",
            {"code": 500, "message": "internal"},
            {"detail": ""},
            ["err"],
            [""],
            True,
            False,
            1,
            0,
        ]
        for err in bad_errors:
            with self.subTest(location="top_level", err=err):
                payload = _jsonl(
                    {
                        "event": "result",
                        "error": err,
                        "result": {"status": "SUCCESS", "response": "ok"},
                    }
                )
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

            with self.subTest(location="nested_result", err=err):
                payload = _jsonl(
                    {
                        "event": "result",
                        "result": {"status": "SUCCESS", "response": "ok", "error": err},
                    }
                )
                with self.assertRaises(ValueError):
                    extract_result(payload, 0)

    def test_lone_surrogate_in_response_rejected(self) -> None:
        payload = (
            b'{"event":"result","result":{"status":"SUCCESS","response":"'
            + b"\\uD800"
            + b'"}}\n'
        )
        with self.assertRaises(ValueError):
            extract_result(payload, 0)

    def test_errors_never_echo_input_content(self) -> None:
        canary = "FICTIONAL_CANARY_TOKEN_9472"
        cases: list[tuple[bytes, int]] = [
            (b"broken " + canary.encode("utf-8") + b"\n", 0),
            (b"\xff" + canary.encode("utf-8"), 0),
            (_jsonl({"event": "result", "error": canary, "result": {"status": "SUCCESS", "response": "ok"}}), 0),
            (_jsonl({"event": "result", "result": {"status": "SUCCESS", "response": "ok", "error": canary}}), 0),
            (_jsonl({"event": "result", "result": {"status": canary, "response": "ok"}}), 0),
            (_jsonl({"event": "result", "result": {"status": "SUCCESS", "response": canary + ("a" * MAX_RESPONSE_CHARS)}}), 0),
            (_jsonl({"event": "result", "result": {"status": "SUCCESS", "response": canary}}), 2),
            (
                _jsonl(
                    {"event": "result", "result": {"status": "SUCCESS", "response": canary}},
                    {"event": "log", "text": canary},
                ),
                0,
            ),
        ]
        for payload, code in cases:
            with self.subTest(code=code, sample=payload[:32]):
                with self.assertRaises(ValueError) as ctx:
                    extract_result(payload, code)
                exc = ctx.exception
                self.assertNotIn(canary, str(exc))
                self.assertNotIn(canary, repr(exc))
                self.assertIsNone(exc.__cause__)
                self.assertIsNone(exc.__context__)


if __name__ == "__main__":
    unittest.main()
