"""Discover the resident Strata text model and create a private Pi run profile."""

import http.client
import ipaddress
import json
from pathlib import Path
import re
import ssl
import time
from urllib.parse import urlsplit


MAX_BODY = 256 * 1024
SEGMENT = r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}"
SAFE_ID = re.compile(rf"{SEGMENT}(?:/{SEGMENT})?")
KEY_ENV = "JSIG_STRATA_API_KEY"
INVALID = "Invalid Strata model metadata"
AUTH = "Strata authentication requires a supported literal key over HTTPS or loopback"


class SelectionError(RuntimeError):
    """Messages must not include endpoint details, configuration or server data."""


def require(ok, message):
    if not ok:
        raise SelectionError(message)


def unique(pairs):
    if len(pairs) != len(dict(pairs)):
        raise ValueError("duplicate JSON key")
    return dict(pairs)


def _provider():
    try:
        with (Path.home() / ".pi" / "agent" / "models.json").open("rb") as stream:
            raw = stream.read(1024 * 1024 + 1)
        require(len(raw) <= 1024 * 1024, "Pi model registry too large")
        providers = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique)["providers"]
        require(isinstance(providers, dict)
                and [p for p in providers if p.casefold() == "strata"] == ["Strata"],
                "Expected a single Strata provider in Pi models.json")
        provider = providers["Strata"]
        require(isinstance(provider, dict) and "baseUrl" in provider,
                "Strata requires baseUrl in Pi models.json")
        return provider
    except (OSError, ValueError, KeyError, TypeError, RecursionError):
        raise SelectionError("Cannot read Strata configuration in Pi models.json") from None


def _endpoint(provider):
    base = provider["baseUrl"]
    problem = "Pi Strata baseUrl must be an HTTP(S) /v1 endpoint"
    require(isinstance(base, str) and base.isascii() and not re.search(r"[\x00-\x20\x7f\\?#@%]", base),
            problem)
    try:
        url = urlsplit(base)
        require(url.scheme in ("http", "https") and url.hostname and url.path in ("/v1", "/v1/")
                and url.port != 0 and re.fullmatch(r"(?:[a-zA-Z0-9.-]+|\[[a-fA-F0-9:]+\])(?::[0-9]+)?",
                                                   url.netloc), problem)
        return url
    except ValueError:
        raise SelectionError(problem) from None


def _trusted(provider):
    url = _endpoint(provider)
    local = url.hostname == "localhost"
    try:
        local = local or ipaddress.ip_address(url.hostname).is_loopback
    except ValueError:
        pass
    return url.scheme == "https" or local


def _key(provider):
    key = provider.get("apiKey")
    # Only existing literal credentials. Never evaluate commands or look up
    # arbitrary environment variable names supplied by the source profile.
    require(_trusted(provider) and isinstance(key, str)
            and re.fullmatch(r"[A-Za-z0-9._~+/-]{1,1024}={0,2}", key)
            and not re.fullmatch(r"[A-Z_][A-Z_0-9]*", key), AUTH)
    return key


def _read(response):
    deadline = time.monotonic() + 5
    body = bytearray()
    while chunk := response.read1(min(16384, MAX_BODY + 1 - len(body))):
        body.extend(chunk)
        require(len(body) <= MAX_BODY, "Strata metadata exceeded size limit")
        require(time.monotonic() < deadline, "Strata metadata request timed out")
    try:
        result = json.loads(body.decode("utf-8"), object_pairs_hook=unique)
        require(isinstance(result, dict), INVALID)
        return result
    except (ValueError, RecursionError):
        raise SelectionError(INVALID) from None


def metadata(provider, path="/v1/models"):
    """Direct GET only, no redirects. One auth challenge and one transient retry."""
    require(path in ("/v1/models", "/health"), INVALID)
    url = _endpoint(provider)
    client = http.client.HTTPSConnection if url.scheme == "https" else http.client.HTTPConnection
    headers = {"Accept": "application/json"}
    retried = False
    while True:
        conn = client(url.hostname, url.port, timeout=5)
        try:
            conn.request("GET", path, headers=headers)
            response = conn.getresponse()
            if response.status == 200:
                return _read(response)
            if response.status == 401 and "Authorization" not in headers:
                headers["Authorization"] = "Bearer " + _key(provider)
                continue
            require(response.status not in (401, 403), "Strata authentication rejected")
            require(not 300 <= response.status < 400, "Strata metadata redirect refused")
            require(response.status in (408, 429, 500, 502, 503, 504), "Strata metadata request refused")
            problem = "Strata metadata service unavailable"
        except ssl.SSLError:
            raise SelectionError("Strata TLS verification failed") from None
        except TimeoutError:
            problem = "Strata metadata request timed out"
        except ConnectionRefusedError:
            problem = "Strata connection refused"
        except (http.client.HTTPException, OSError, ValueError, OverflowError):
            problem = "Strata metadata connection failed"
        finally:
            conn.close()
        require(not retried, problem)
        retried = True
        time.sleep(0.2)


def _candidate(payload):
    require(isinstance(payload, dict) and isinstance(payload.get("data"), list), INVALID)
    candidates, aliases = [], {}
    needs_health = False
    for row in payload["data"]:
        require(isinstance(row, dict) and row.get("object", "model") == "model", INVALID)
        architecture = row.get("architecture", {})
        require(isinstance(architecture, dict), INVALID)
        outputs = architecture.get("output_modalities", row.get("output_modalities", ["text"]))
        require(isinstance(outputs, list) and outputs and all(isinstance(s, str) for s in outputs), INVALID)
        inputs = architecture.get("input_modalities", row.get("input_modalities", ["text"]))
        require(isinstance(inputs, list) and inputs and all(isinstance(s, str) for s in inputs), INVALID)
        if outputs != ["text"] or "text" not in inputs:
            continue
        require(row.get("owned_by", "strata") == "strata", "Unexpected Strata model owner")
        status = row.get("status")
        if isinstance(status, dict):
            status = status.get("value")
        if status == "unloaded" or ("status" not in row and row.get("loaded") is False):
            require(row.get("loaded", False) is False, "Conflicting Strata loaded status")
            continue
        require(("status" not in row or status == "loaded") and row.get("loaded", True) is True,
                "Strata did not confirm loaded status")
        name = row.get("id")
        require(isinstance(name, str) and name, INVALID)
        if "alias_of" in row:
            require(name not in aliases and isinstance(row["alias_of"], str), "Conflicting Strata aliases")
            aliases[name] = row["alias_of"]
        else:
            candidates.append(row)
            needs_health |= "status" not in row or "owned_by" not in row
    require(candidates, "No loaded Strata text model")
    require(len(candidates) == 1, "Ambiguous Strata metadata: multiple text models")
    model = candidates[0]
    canonical = model["id"]
    # Pi strips a provider prefix from --model even when --provider is explicit.
    require(SAFE_ID.fullmatch(canonical) and not canonical.lower().startswith("strata/")
            and ".." not in canonical, "Unsafe Strata model ID")
    declared = model.get("aliases", [])
    require(isinstance(declared, list) and all(isinstance(s, str) and s for s in declared)
            and canonical not in declared and canonical not in aliases
            and all(target == canonical for target in aliases.values()), "Conflicting Strata aliases")
    return model, needs_health


def _select(provider, payload):
    model, needs_health = _candidate(payload)
    if needs_health:
        health = metadata(provider, "/health")
        require(health.get("service") == "strata" and health.get("loaded") is True
                and health.get("model") == model["id"], "Strata health did not confirm the exact loaded model")
    return model


def select(provider, payload):
    return _select(provider, payload)["id"]


def _discover():
    provider = _provider()
    return provider, _select(provider, metadata(provider))


def resolve():
    """Read the scheduled account's standard Pi profile on every invocation."""
    return _discover()[1]["id"]


def _compat(config):
    # Pi 0.73.1 OpenAI-completions allowlist; never pass headers, routing,
    # executable values, arbitrary model/provider fields or endpoint overrides.
    values = config.get("compat")
    if not isinstance(values, dict):
        return {}
    result = {k: values[k] for k in ("supportsStore", "supportsDeveloperRole", "supportsReasoningEffort",
                                    "supportsUsageInStreaming", "requiresToolResultName",
                                    "requiresAssistantAfterToolResult", "requiresThinkingAsText",
                                    "requiresReasoningContentOnAssistantMessages", "supportsStrictMode")
              if type(values.get(k)) is bool}
    if values.get("maxTokensField") in ("max_tokens", "max_completion_tokens"):
        result["maxTokensField"] = values["maxTokensField"]
    return result


def _limit(maximum, fallback, *values):
    valid = [v for v in values if type(v) is int and 0 < v <= maximum]
    return min(valid, default=fallback)


def _model(provider, row, *, expanded=False):
    models = provider.get("models")
    exact = [m for m in (models if isinstance(models, list) else [])
             if isinstance(m, dict) and m.get("id") == row["id"]]
    settings = exact[0] if len(exact) == 1 else {}
    limit = row.get("limit")
    limit = limit if isinstance(limit, dict) else {}
    context = _limit(2_097_152, 8192, settings.get("contextWindow"), row.get("context_length"),
                     row.get("max_model_len"), limit.get("context"))
    # Keep prompt headroom even on an expanded retry. Neither an explicit
    # per-model limit nor a server output cap can be raised by retrying.
    budget = min(16_384, context // 2) if expanded else min(8192, context // 4)
    output = min(max(1, budget), _limit(262_144, 16_384, settings.get("maxTokens"), limit.get("output")))
    model = {"id": row["id"], "input": ["text"], "reasoning": settings.get("reasoning") is True,
             "contextWindow": context, "maxTokens": output}
    compat = _compat(provider) | _compat(settings)
    if compat:
        model["compat"] = compat
    return model


def profile(directory: Path, *, expanded=False) -> tuple[str, dict[str, str]]:
    """Generate only models.json in a new caller-owned temporary directory."""
    provider, row = _discover()
    key = _key(provider) if _trusted(provider) and provider.get("apiKey") not in (None, "") else "strata-local"
    isolated = {"baseUrl": provider["baseUrl"].rstrip("/"), "api": "openai-completions",
                "apiKey": KEY_ENV, "models": [_model(provider, row, expanded=expanded)]}
    try:
        require(directory.is_dir() and not directory.is_symlink() and not any(directory.iterdir()),
                "Pi run directory must be empty and private")
        with (directory / "models.json").open("x", encoding="utf-8") as stream:
            json.dump({"providers": {"Strata": isolated}}, stream)
        return row["id"], {"PI_CODING_AGENT_DIR": str(directory.resolve()), KEY_ENV: key}
    except OSError:
        raise SelectionError("Cannot create private Pi run profile") from None
