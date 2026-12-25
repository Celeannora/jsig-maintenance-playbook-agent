"""Match Strata's current text model to Pi's registered IDs; never run inference."""

import http.client
import ipaddress
import json
from pathlib import Path
import re
import time
from urllib.parse import urlsplit


MAX_BODY = 256 * 1024
SAFE_ID = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,127}")
QWEN = re.compile(r"qwen4[-_.][A-Za-z0-9._-]+", re.I | re.ASCII)
QUANT = re.compile(r"(?:^|[-_.])(i?q[0-9]+(?:_[a-z0-9]+)*)(?=\.gguf$|$)", re.I | re.ASCII)


class SelectionError(RuntimeError):
    """Messages must not include endpoint details, configuration or server data."""


def require(ok, message):
    if not ok:
        raise SelectionError(message)


def unique(pairs):
    if len(pairs) != len(dict(pairs)):
        raise ValueError("duplicate JSON key")
    return dict(pairs)


def select(provider, payload):
    models = provider["models"]
    require(isinstance(models, list), "Invalid Strata model registry")
    registered = [model["id"] for model in models]
    require(all(isinstance(name, str) for name in registered)
            and len(set(name.casefold() for name in registered)) == len(registered),
            "Invalid or ambiguous Pi model IDs")
    data = payload["data"]
    require(isinstance(data, list), "Invalid Strata model list")
    loaded = []
    aliases = []
    for row in data:
        if row.get("architecture", {}).get("output_modalities") == ["image"]:
            continue
        status = row.get("status")
        if isinstance(status, dict):
            status = status.get("value")
        if status == "unloaded":
            continue
        require(status == "loaded" and row.get("loaded", True) is True,
                "Strata did not confirm loaded status")
        require(row.get("owned_by", "strata") == "strata", "Unexpected model owner")
        if "alias_of" in row:
            aliases.append(row)
        else:
            loaded.append(row)
    require(len(loaded) == 1, "Expected exactly one loaded Strata text model")
    model = loaded[0]
    canonical = model["id"]
    require(SAFE_ID.fullmatch(canonical), "Unsafe Strata model ID")
    names = model.get("aliases", [])
    require(isinstance(names, list) and all(isinstance(s, str) for s in names),
            "Invalid Strata alias list")
    linked = set(names)
    for row in aliases:
        require(row["alias_of"] == canonical, "Conflicting Strata aliases")
        linked.add(row["id"])
    if canonical in registered:
        chosen = canonical
    else:
        matches = [name for name in registered if name in linked and QWEN.fullmatch(name)]
        require(len(matches) == 1, "No unique registered Qwen4 match for loaded Strata model")
        chosen = matches[0]
    require(SAFE_ID.fullmatch(chosen) and QWEN.fullmatch(chosen),
            "Expected a registered Qwen4 model")
    quant = QUANT.search(canonical)
    if quant:
        target = QUANT.search(chosen)
        require(target and target[1].casefold() == quant[1].casefold(),
                "Registered alias conflicts with the loaded quantization")
    return chosen


def metadata(provider):
    base = provider["baseUrl"]
    require(isinstance(base, str) and base.isascii() and not re.search(r"[\s\\?#@]", base),
            "Invalid Pi Strata endpoint")
    url = urlsplit(base)
    require(url.scheme in ("http", "https") and url.hostname and url.path in ("/v1", "/v1/")
            and url.port != 0, "Pi Strata baseUrl must be an HTTP(S) /v1 endpoint")
    secure = url.scheme == "https"
    client = http.client.HTTPSConnection if secure else http.client.HTTPConnection
    headers = {"Accept": "application/json"}
    # Direct connection only: do not use system proxies or follow redirects.
    for attempt in range(2):
        conn = client(url.hostname, url.port, timeout=5)
        try:
            conn.request("GET", "/v1/models", headers=headers)
            response = conn.getresponse()
            if response.status == 401 and not attempt:
                # Never execute Pi's command-based providers or expand environment keys.
                key = provider.get("apiKey")
                local = url.hostname == "localhost"
                try:
                    local = local or ipaddress.ip_address(url.hostname).is_loopback
                except ValueError:
                    pass
                require((secure or local) and isinstance(key, str)
                        and re.fullmatch(r"[A-Za-z0-9._~+/-]{1,1024}={0,2}", key)
                        and not re.fullmatch(r"[A-Z_][A-Z_0-9]*", key),
                        "Strata metadata requires supported Pi authentication")
                headers["Authorization"] = "Bearer " + key
                continue
            require(response.status == 200, "Strata metadata request refused")
            deadline = time.monotonic() + 5
            body = bytearray()
            while chunk := response.read1(min(16384, MAX_BODY + 1 - len(body))):
                body.extend(chunk)
                require(len(body) <= MAX_BODY and time.monotonic() < deadline,
                        "Strata metadata exceeded limits")
            return json.loads(body.decode("utf-8"), object_pairs_hook=unique)
        finally:
            conn.close()


def resolve():
    """Read the scheduled account's standard Pi profile on every invocation."""
    problem = "Cannot read Strata configuration in Pi models.json"
    try:
        path = Path.home() / ".pi" / "agent" / "models.json"
        with path.open("rb") as stream:
            raw = stream.read(1024 * 1024 + 1)
        require(len(raw) <= 1024 * 1024, "Pi model registry too large")
        providers = json.loads(raw.decode("utf-8-sig"), object_pairs_hook=unique)["providers"]
        require([p for p in providers if p.casefold() == "strata"] == ["Strata"],
                "Expected a single Strata provider in Pi models.json")
        provider = providers["Strata"]
        require(isinstance(provider, dict) and "models" in provider and "baseUrl" in provider,
                "Strata requires baseUrl and models in Pi models.json")
        problem = "Cannot reach Strata or read model metadata"
        return select(provider, metadata(provider))
    except SelectionError:
        raise
    except (OSError, http.client.HTTPException, KeyError, ValueError, AttributeError,
            TypeError, RecursionError, OverflowError):
        raise SelectionError(problem) from None
