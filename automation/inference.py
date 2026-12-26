"""One isolated Pi generation. The caller owns retry policy and deadlines."""

import json
import os
from pathlib import Path
import tempfile
import time

import strata


class Truncated(RuntimeError):
    """Output exhausted the generation budget. Do not reuse partial text."""

    def __init__(self, message, model=None):
        super().__init__(message)
        self.model = model


class Unreadable(RuntimeError):
    """Pi's output did not contain exactly one assistant reply."""


class BadReply(Unreadable):
    """The model answered, but not with usable text. Not a provider outage."""


class ToolCall(BadReply):
    """The model tried to call a tool, so Pi ran a second turn."""


def _unreadable(stream):
    """Describe the stream's shape using fixed labels only, never its content."""
    seen, unparsed, tool = [], 0, False
    for line in stream.split("\n"):
        if not line.strip():
            continue
        try:
            event = json.loads(line)
            if event["type"] != "message_end":
                continue
            role, stop = event["message"]["role"], event["message"].get("stopReason")
            role = role if role in ("user", "assistant", "toolResult") else "other"
            if stop in ("stop", "length", "error", "aborted", "toolUse"):
                role += ":" + stop
            tool = tool or role in ("toolResult", "assistant:toolUse")
            seen.append(role)
        except (ValueError, KeyError, TypeError, AttributeError, RecursionError):
            unparsed += 1
    message = ("Invalid Pi event stream; expected one completed assistant message "
               f"(saw {', '.join(seen[:8]) or 'no messages'}; unreadable lines: {unparsed})")
    return (ToolCall if tool else Unreadable)(message)


def _assistant(stream):
    """Accept one completed assistant message, not deltas or agent_end copies."""
    message = None
    try:
        # JSON strings may contain Unicode line separators. Only LF frames events.
        for line in stream.split("\n"):
            if not line.strip():
                continue
            event = json.loads(line, object_pairs_hook=strata.unique)
            if not isinstance(event, dict) or not isinstance(event.get("type"), str):
                raise ValueError
            if event["type"] != "message_end":
                continue
            item = event["message"]
            role = item["role"]
            if not isinstance(role, str):
                raise ValueError
            # Prompt, system and other setup messages are not replies. A tool
            # result means the model started a second turn, so still reject it.
            if role not in ("assistant", "toolResult"):
                continue
            if role != "assistant" or message is not None:
                raise ValueError
            message = item
        if message is None:
            raise ValueError
        return message
    except (ValueError, KeyError, TypeError, RecursionError):
        raise _unreadable(stream) from None


def _result(stream, chosen, elapsed_ms, log, require):
    message = _assistant(stream)
    require(message.get("model", chosen) == chosen and message.get("provider", "Strata") == "Strata",
            "Unexpected Pi response model or provider")
    stop = message.get("stopReason")
    require(stop in ("stop", "length", "error", "aborted", "toolUse"), "Invalid Pi stop reason")
    usage = message.get("usage")
    require(isinstance(usage, dict) and all(type(usage.get(k)) is int and 0 <= usage[k] <= 2**31
                                            for k in ("input", "output")), "Invalid Pi token usage")
    log("generation", model=chosen, stop=stop, input_tokens=usage["input"],
        output_tokens=usage["output"], elapsed_ms=elapsed_ms)
    if stop == "length":
        raise Truncated("Pi output truncated at token limit", chosen)
    if stop == "toolUse":
        raise ToolCall("Pi assistant tried to call a tool")
    require(stop == "stop" and not message.get("errorMessage"), "Pi generation did not complete normally")
    content = message.get("content")
    if not (isinstance(content, list) and all(
            isinstance(block, dict) and (block.get("type") == "thinking" or
                                         (block.get("type") == "text" and isinstance(block.get("text"), str)))
            for block in content)):
        raise BadReply("Invalid Pi assistant content")
    text = "".join(block["text"] for block in content if block["type"] == "text")
    if not text.strip():
        raise BadReply("Pi assistant returned no text")
    return text


def model(prompt, logs, log, command, require, timeout=600, expanded=False, expected_model=None):
    roaming = os.getenv("APPDATA") or r"C:\Users\Administrator\AppData\Roaming"
    pi = Path(os.getenv("JSIG_PI_CMD") or Path(roaming) / "npm/pi.cmd")
    require(pi.is_absolute() and pi.is_file(), "pi launcher missing; set JSIG_PI_CMD")
    args = [str(pi), "--print", "--mode", "json", "--no-session", "--no-tools", "--no-extensions",
            "--no-skills", "--no-context-files", "--no-prompt-templates", "--no-themes"]
    with tempfile.TemporaryDirectory(dir=logs) as temp:
        directory = Path(temp).resolve()
        cwd, agent = directory / "work", directory / "agent"
        cwd.mkdir()
        agent.mkdir()
        chosen, child_env = strata.profile(agent, expanded=expanded)
        require((expected_model is None and not expanded) or chosen == expected_model,
                "Strata model changed or was not pinned for retry")
        # One-shot calls must not start a second generation for summarization,
        # even when Pi's default compaction reserve exceeds the entire context.
        with (agent / "settings.json").open("x", encoding="utf-8") as stream:
            json.dump({"compaction": {"enabled": False},
                       "retry": {"enabled": False, "provider": {"maxRetries": 0}}}, stream)
        log("model_selected", provider="Strata", model=chosen)
        args.extend(["--provider", "Strata", "--model", chosen])
        start = time.monotonic()
        stream = command(cwd, *args, prompt=prompt, timeout=timeout,
                         child_env={**child_env, "PI_CODING_AGENT_DIR": str(agent)})
        return _result(stream, chosen, int((time.monotonic() - start) * 1000), log, require)
