"""Pure, one-file UTF-8 recipes. No filesystem discovery or project execution."""

import ast
import codecs
import hashlib

_PY = "execution-plan/tools/start_here.py"
_PY_HASH = "b8900f8b08b98b665ea09b6d36e01006f18fc22801073280849722bb3ecd9330"
_PS_DIR = "execution-plan/mrc-cards/scripts"
OLD_APPEND = b"Add-Content -LiteralPath $OutputPath -Value $Line"
NEW_APPEND = OLD_APPEND + b" -Encoding UTF8"
_FRESH = b"New-Item -ItemType File -Path $OutputPath -Force | Out-Null"
_HELPERS = (
    b"function Write-ReportLine {\n    param([string] $Line)\n    " + OLD_APPEND + b"\n}",
    b"function Write-ReportLine { param([string] $Line) " + OLD_APPEND + b" }",
)

# Reviewed source at 380ebab, ignoring only UTF-8 BOM and CRLF checkout
# differences. Without a PowerShell parser, never infer eligibility merely
# from a textual match (which could also be inside comments or here-strings).
_PS_BASE = {
    1: "07bc00c94b80ec666a8e65de8623671b765680b7048648385b1a9ffa9657c64c",
    2: "28354f2384ee2923d8220c96236f19f313c1e8ac70cfaf36b31da02af8c5e194",
    3: "aff7455764684a3e0c35aa3e5144964622dd4cdc0fb8d5ef07293e99aee0f51d",
    4: "835c17239111056ee91f9b496fdb859745372973c63d82965ef27d95316b3bce",
    5: "bc5ea9e092eba0301bbb382f70411f270d26df236a503785c40fbb2876fb49d5",
    6: "73ce122b86d0cd9127a6f4f4e52121181cc2567d2b5b774eb9e2aefeed0c8c0a",
    7: "f16f0c32e89c123c7c8a7c11e44df22b00de8527b66700403d947fa6c2866693",
    8: "0d816073f1071e825048f1803a741fe0488c06f5b97dc6d977a6ca1106d76bbf",
    9: "2607ec89e02e251aa547fdf183ae0667a00dbaa59d0c8151c9d5fa345596d882",
    10: "12d5214e50f056a23dacbbb6c2aabebcf93a0edfc02d144550b41c57675e2ba2",
    11: "906fc4f3786a4d474b786f098b34dec049f6408618ec09432fc7148010fb2ea8",
    12: "96a8ab95da5b2fcc392c90e00565d81d4d65632adf7f908eac697afa97950170",
    13: "c649a3a361cdf8a4e76191633d2f304b0ed2510a9fbc1fe5fcac93fdbf061662",
    14: "ad638d3f4961cc38381f7bdd4bbb5ab22a31b40061fc35312f2ca8d8db9f3538",
    15: "4cf97e748230bcb42fa086fba85fc393408efa69477fc7b231a59bb1655207bb",
    16: "9c9f831fad45af7380187dcc7a6fb82607862a795f492c41e3f77f6eafe4ea6a",
    17: "b29b66578c41be32a16706ffd2cfe2203941b89efcdd0f4684cfc6cf96a7bf6a",
    18: "781e23e7e0b5ce07d913bce1a8aab0fb0329f9ac577413c0eee99adc2450d76c",
    19: "694d59c8df0c3e8d699fe18031ebec36db37bd236ab79aaf6405851f42d1b46d",
    20: "09f0a0fa4dc699a2aaa0750ae6d55f1b7c664d9f3a111e044bbfce50a2882c17",
    21: "eb33d78ee431d7d80304acd729e49df66abf1faf9618293e3708420a92904a77",
    23: "983a82bfc50149e7d470283bc8cf2fe1921686e8183db2127649bd32a0c14a87",
    24: "cc084b0183bc8ac2303be734081bce80f32f72bacc3a45519032e2ed28186c42",
    25: "4e2e946b8171e7c9975a517d5cb171622619c79ef0c22b11a1f4016027ac4c56",
    26: "966da5280205407087e8820115b581f755a39d1dff640739d2844f29e7ee0b4e",
    27: "d5f494005d03feaf1b30988e34a402cbe40feb3f3ad4c9bc0d49c431fbd9e0ce",
    29: "0c58b485c907312f927b0745732a7de697be80e3956de68c195bfc51025b68fe",
    31: "c533fdf3a2651a1f4ca4c9384f4280b39a5c424d5bf4bb638f7ae329c9cb0e6d",
    32: "f7a6b75e933d460d5f06addf0b0f7d3ea8c530a2c459942f537c9cc99f2a812a",
    33: "366eeea3e571986576dcfad6026af922c89180ff705ca0b71a83c0d517790045",
    34: "bef21d592c774756aa73e7c5c3a2f494d048057efe68ece83e5f4e85a89a6594",
    35: "4cec9df8818a8b9684fda1419f5c8d1fda524a6d53502d8989cf40c7ee0ee90b",
    36: "35242da672003070e14d86b732d9ae4c9ea95e63a02b53b11552c25f27a85e1c",
    38: "180eb4ae822892d7d05f22d3b4b4a75f1b8ded6b7789d9bab500ea336d593d81",
    39: "340def80dcb51665ff1ab6de605a9ba7cc6515be09c3f82faa444d7c7fc2991d",
    40: "c5acc990122ad548cb7cd8da90186db4ea78960e4b9b10207e1bfd5c08e6d723",
    41: "d9478be648ba3831468add85f792190f637af07f3a00caf3ec76eea3febd2f86",
    42: "54da20678e92fdeaba513f17ed2d4b44f982014c88dcad1276c807dabd692bbf",
    43: "d917263f62931cadb9b2c3ab0c0335afedc0ce90d3fa564971358c36bf0a6d82",
    44: "52468201a44c2278c91b0be86c1afe7e74cafcf071b58529605fe23dfb8799b5",
    45: "d0b81f21114d51077fde0885fe47123890d014106fdb99376661dc65f3706621",
    46: "e83ec6483f95c1cd2fd328229c455501b3353d7e58d46a1bfabf4ad3c4bb6aa2",
    47: "295aa958fc1c8ba7299059008eea4e689ef511c2374fc3eaa977841868966c68",
    48: "fd0538acae4532affebd39a8b45dc48ec7538540c7d63077073a9b980936636a",
    49: "b9da571a021874cdabfccbfba2a0e7b47d28ddedf87201ba39ff116ab3236dbf",
    50: "76b38d57209cdf039f8ac3191868e3be1fda2944b062c25fdff16bf7617e9493",
    51: "770a1a03243501ea1e837ffe8c2e9d455147c6a03007b0c70ce1cc75e77b9169",
    52: "149202b83eb6b8fdc9c0da24da0821614a7d1e637be896016d02028df74b2d06",
    53: "2e1bde72a39d5283d299091e8b80421d4883140b30c60b74803d8cdfec296928",
    54: "af908c2a842d0fefc94495076d75bd55de9f6271a48361379c21a8048ed6bb0d",
    55: "93ff57acac6a2d18cb2ee21baeede6920a84b75f98231b413d9c0e4ef7dfb3bc",
    56: "aa5b53edce646c38e175e733fb197a63664054fa2d7de26cdf103e93ece6a6e9",
    57: "446c6160a4cdd4ae8d27a82d56633c8b21af7d108fe0725fa98255e31070d4ee",
    58: "d255c5fc613d62f39fe8c776853e0b54ca9ece19b5008d0ed30f783190834351",
    59: "9e2ff9b3d9c41f13f51f3d9e55991192c3d5cd44bacac03f0ed91cd3e5dec050",
    60: "21847652a86da218ea250f0d04289655d873ee0d4abea966b163e91938838aa7",
    61: "2aa6265bb74aa3dbb2bf943053fe039985dac49d250ef0f85ca221b25117a277",
    62: "80921d6d509384547f9fabc90614a6abd218b4d78954608cf723d5418000bcb7",
    63: "d47a96c0f778417f83ed88df908fae8135adb81d13e89ee77019ca370cddbccd",
    64: "5b81f6c52b87c3b400478406065e8df1e2d5b6567beedb155ac686d6472a9d21",
    65: "a1567837a93eaf86f7823e4e18591564eea3c0aca1e65a4129894f21d815b4d2",
    66: "77a4ba62dab353b2cf4fd669aa22af5799b897fb2a9c452bf8377117745cf258",
    67: "c59997171c8babb058e7b4f58c96836a4f63b5153fa0049401b910563eb8a333",
    68: "d86a73a9ca04e7f4266f3da6feb0aaa6b9b22e94bb6a0565e1175c698a0155af",
    69: "e3ca1cc09744e5e013fd5460fe4f83bc768fa682da3d2c2beaa119fae75c109c",
    70: "1da3a52bf6234d18855d2b6d73064b510e4baad4b66d905345f53bdc4e14e25f",
    71: "1139cf694d0016a0b747f2b232f797c6a033f3c034a5c8e5b151e879472eb3f5",
    72: "cbdf21f1cebfb37a915d6fc55909188639f8356499a2fee5980f1d30d8d0be04",
    73: "2f69260f117031763ca8619245d0fa9d453ffff8d03af9e0941b9d51c74dd08a",
    74: "6c921156b3eae0f79a1f9042c6e95bc140df1202f9a316bb1dac0652cb2e6bad",
    75: "16fa7937c7b742daeae09525db674a6bb0b0df2cfa17f196eca2f9e482176f9b",
    76: "a4be4e606276b252a12f1cfdf397968afb5c744e1bdd8bbe86db4737ea3c308b",
    77: "7e7032a84f289dccef9243a5c156e0eb25d904a5d30c359e8efcb0f9f6e722a0",
    81: "7517af424fafab5ced1d129648ca6c918a502925d9816e70250f21d8458afe38",
    82: "8e20b69c199fcb7b5112972739a3fbeafc8340f9fa0f60e803b66a0376027431",
    83: "5438bb31bf3f0d0e96e6b30196692448b0da0e4502ccfd739c90f4f2c60af265",
    84: "3ffc032bc52404743a63e0a8bab71744102f0838c78de88ed30877c712c32b40",
}
PS_HASHES = {f"{_PS_DIR}/MRC-OPS-{n:03d}.ps1": digest for n, digest in _PS_BASE.items()}


def paths() -> tuple[str, ...]:
    return (_PY, *PS_HASHES)


def info(path: str) -> dict:
    if path == _PY:
        return {
            "recipe": "python-json-utf8",
            "priority": 2,
            "title": "Read reference JSON explicitly as UTF-8",
            "evidence": "Four json.loads calls use locale-default read_text(); a UTF-8 café may fail under ASCII.",
            "steelman": "UTF-8 hosts already work. Check that only known UTF-8 reference databases are affected.",
            "acceptance": "Four UTF-8 arguments only; compiled AST and exact source delta checked.",
            "preserve": "Leave other reads, error handling, database selection and writes untouched.",
        }
    if path in PS_HASHES:
        return {
            "recipe": "powershell-report-utf8",
            "priority": 3,
            "title": "Specify UTF-8 in Write-ReportLine",
            "evidence": "Add-Content leaves encoding implicit; legacy code pages can lose names such as 東京.",
            "steelman": "Modern defaults may suffice. Windows PowerShell can emit a BOM; check consumer compatibility.",
            "acceptance": "Static only: pinned fresh report helper gains -Encoding UTF8 once. No PowerShell runtime test.",
            "preserve": "Keep path, value, line order, checks, exit codes and all other output commands unchanged.",
        }
    raise ValueError("Not an approved code repair path")


def examples(path: str) -> tuple[str, str]:
    if path == _PY:
        return "json.loads(path.read_text())", 'json.loads(path.read_text(encoding="utf-8"))'
    if path in PS_HASHES:
        return OLD_APPEND.decode(), NEW_APPEND.decode()
    raise ValueError("Not an approved code repair path")


def normalized_ps(data: bytes) -> bytes:
    """Canonical bytes for hash comparison only; do not render from these."""
    return data.removeprefix(codecs.BOM_UTF8).replace(b"\r\n", b"\n")


def _python(before: bytes) -> bytes | None:
    # Use exact call strings: no global rewrite of read_text or the saved-key read.
    if hashlib.sha256(normalized_ps(before)).hexdigest() != _PY_HASH:
        return None
    after = before
    for name in (b"path", b"db_path"):
        after = after.replace(b"json.loads(" + name + b".read_text())",
                              b"json.loads(" + name + b'.read_text(encoding="utf-8"))')
    return after


def _known_script(path: str, data: bytes) -> bool:
    digest = PS_HASHES[path]
    if hashlib.sha256(data).hexdigest() == digest:
        return True
    # Only the independent table-format recipe may have been applied first.
    wrapped = b"Detail -AutoSize -Wrap | Out-String -Width 240"
    if data.count(wrapped) != 1:
        return False
    original = data.replace(wrapped, b"Detail -AutoSize | Out-String")
    return hashlib.sha256(original).hexdigest() == digest


def repair(path: str, before: bytes) -> bytes | None:
    """Return the sole proposed edit, or None for drift, unknown or finished work."""
    if path == _PY:
        return _python(before)
    if path not in PS_HASHES or before.count(OLD_APPEND) != 1 or NEW_APPEND in before:
        return None
    data = normalized_ps(before)
    if sum(data.count(helper) for helper in _HELPERS) != 1 or _FRESH not in data.splitlines():
        return None
    if not _known_script(path, data):
        return None
    return before.replace(OLD_APPEND, NEW_APPEND, 1)


def _check_ast(before: bytes, after: bytes) -> None:
    expected = ast.parse(before, filename=_PY)
    sites = {"_report_db": "path", "setup_stig": "db_path",
             "_first_id_in_db": "path", "_pick_sample_id": "path"}
    for fn in expected.body:
        if not isinstance(fn, ast.FunctionDef) or fn.name not in sites:
            continue
        call = ast.parse(f"json.loads({sites.pop(fn.name)}.read_text())", mode="eval").body
        matches = [n for n in ast.walk(fn) if isinstance(n, ast.Call) and ast.dump(n) == ast.dump(call)]
        if len(matches) != 1:
            raise ValueError("Unexpected JSON call count")
        matches[0].args[0].keywords.append(ast.keyword(arg="encoding", value=ast.Constant("utf-8")))
    if sites or ast.dump(expected) != ast.dump(ast.parse(after, filename=_PY)):
        raise ValueError("JSON reads changed outside approved AST sites")
    compile(after, _PY, "exec", dont_inherit=True)


def verify(path: str, before: bytes, after: bytes) -> None:
    """Fail closed on stale inputs, partial changes and extra edits, including trivia."""
    proposed = repair(path, before)
    if proposed is None or after != proposed or repair(path, after) is not None:
        raise ValueError("Expected exactly one eligible, idempotent repair")
    old, new = examples(path)
    if old.encode() not in before or new.encode() not in after or new.encode() in before:
        raise ValueError("Missing approved before/after example")
    if path == _PY:
        _check_ast(before, after)
    elif after.count(NEW_APPEND) != 1 or after.replace(NEW_APPEND, OLD_APPEND) != before:
        raise ValueError("Unexpected PowerShell report change")
