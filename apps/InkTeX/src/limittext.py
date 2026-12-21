from __future__ import annotations

import re

_ARROWS = frozenset({"to", "rightarrow", "longrightarrow"})
_TEXT_CMDS = frozenset({
    "text", "mathrm", "textrm", "textit", "textbf", "textsf", "texttt",
    "textnormal", "textup", "textsl", "textsc", "textmd",
    "mbox", "hbox", "vbox", "fbox", "makebox", "framebox",
    "emph", "intertext", "shortintertext", "operatorname",
    "tag", "label", "ref", "eqref", "cite", "url", "nolinkurl",
})
_TWO_ARG_TEXT_CMDS = frozenset({"href", "parbox"})
_TEXT_ENVS = frozenset({
    "text", "verbatim", "verbatim*", "lstlisting", "minted", "comment", "alltt",
})
_BARE_LIM_RE = re.compile(r"l[ \t]*i[ \t]*m")
_WS_RE = re.compile(r"[ \t]*")


def _match_braces(text: str, start: int) -> int:
    n = len(text)
    if start >= n or text[start] != "{":
        return -1
    depth = 1
    i = start + 1
    while i < n:
        ch = text[i]
        if ch == "\\":
            i += 2
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return -1


def _skip_opt_bracket(text: str, start: int) -> int:
    n = len(text)
    if start >= n or text[start] != "[":
        return -1
    depth = 1
    brace_depth = 0
    i = start + 1
    while i < n:
        ch = text[i]
        if ch == "\\":
            i += 2
            continue
        if ch == "{":
            brace_depth += 1
        elif ch == "}" and brace_depth > 0:
            brace_depth -= 1
        elif brace_depth == 0:
            if ch == "[":
                depth += 1
            elif ch == "]":
                depth -= 1
                if depth == 0:
                    return i + 1
        i += 1
    return -1


def _skip_cmd_args(text: str, i: int, required: int) -> int:
    n = len(text)
    if i < n and text[i] == "*":
        i += 1
    for _ in range(required):
        while True:
            j = _WS_RE.match(text, i).end()
            if j < n and text[j] == "[":
                end = _skip_opt_bracket(text, j)
                if end == -1:
                    return n
                i = end
            else:
                break
        j = _WS_RE.match(text, i).end()
        if j < n and text[j] == "{":
            end = _match_braces(text, j)
            if end == -1:
                return n
            i = end
        else:
            break
    return i


def _read_command(text: str, start: int) -> tuple[str, int]:
    n = len(text)
    i = start + 1
    if i >= n:
        return "", n
    if text[i].isascii() and text[i].isalpha():
        while i < n and text[i].isascii() and text[i].isalpha():
            i += 1
        return text[start + 1 : i], i
    return text[i], i + 1


def _skip_special_command(text: str, start: int) -> tuple[str, int]:
    n = len(text)
    cmd, i = _read_command(text, start)
    if cmd == "verb":
        if i < n and text[i] == "*":
            i += 1
        if i < n:
            end = text.find(text[i], i + 1)
            return cmd, n if end == -1 else end + 1
        return cmd, i
    if cmd in _TEXT_CMDS:
        return cmd, _skip_cmd_args(text, i, 1)
    if cmd in _TWO_ARG_TEXT_CMDS:
        return cmd, _skip_cmd_args(text, i, 2)
    if cmd in ("begin", "end"):
        j = _WS_RE.match(text, i).end()
        if j < n and text[j] == "{":
            end = _match_braces(text, j)
            if end == -1:
                return cmd, n
            env = text[j + 1 : end - 1].strip()
            if cmd == "begin" and env in _TEXT_ENVS:
                marker = re.compile(r"\\end[ \t]*\{[ \t]*" + re.escape(env) + r"[ \t]*\}")
                m = marker.search(text, end)
                return cmd, n if m is None else m.end()
            return cmd, end
    return cmd, i


def _has_approach_arrow(sub: str) -> bool:
    n = len(sub)
    i = 0
    while i < n:
        ch = sub[i]
        if ch == "→":
            return True
        if ch == "%":
            nl = sub.find("\n", i)
            if nl == -1:
                break
            i = nl + 1
            continue
        if ch == "\\":
            cmd, i = _skip_special_command(sub, i)
            if cmd in _ARROWS:
                return True
            continue
        i += 1
    return False


def _is_word_char(ch: str) -> bool:
    return ch.isascii() and (ch.isalnum() or ch == "_")


def normalize_limit(text: str) -> str:
    if not isinstance(text, str):
        raise TypeError("text must be a str")
    n = len(text)
    out: list[str] = []
    i = 0
    while i < n:
        ch = text[i]
        if ch == "%":
            nl = text.find("\n", i)
            end = n if nl == -1 else nl + 1
            out.append(text[i:end])
            i = end
            continue
        if ch == "\\":
            _, end = _skip_special_command(text, i)
            out.append(text[i:end])
            i = end
            continue
        if ch == "l" and (i == 0 or not _is_word_char(text[i - 1])):
            m = _BARE_LIM_RE.match(text, i)
            if m is not None:
                after_lim = m.end()
                j = _WS_RE.match(text, after_lim).end()
                if j < n and text[j] == "_":
                    k = _WS_RE.match(text, j + 1).end()
                    brace_end = _match_braces(text, k)
                    if brace_end != -1 and _has_approach_arrow(text[k + 1 : brace_end - 1]):
                        out.append("\\lim")
                        i = after_lim
                        continue
        out.append(ch)
        i += 1
    return "".join(out)
