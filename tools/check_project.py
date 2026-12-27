#!/usr/bin/env python3
"""Static checker for the Cash Factory Tycoon Luau project.

- Lua block/paren/brace balance per .lua file (comments & strings stripped)
- Contract lint: every Config.X / Util.X used must be defined in Shared modules
- Banned patterns: legacy wait()/spawn(), Luau if-expressions, TODO markers
- JSON validity of default.project.json, file inventory
Usage: python3 check_project.py [project_root]
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/home/z/my-project/download/cash-factory-tycoon")
errors = []


def strip_code(code: str) -> str:
    """Remove comments and string literals so token counting is reliable."""
    out, i, n = [], 0, len(code)
    while i < n:
        s = code[i:]
        m = re.match(r"--\[(=*)\[", s)
        if m:  # long comment --[[ ... ]] / --[=[ ... ]=]
            close = "]" + m.group(1) + "]"
            j = s.find(close, m.end())
            if j == -1:
                errors.append("unterminated long comment")
                i = n
            else:
                i += j + len(close)
            out.append(" ")
        elif s.startswith("--"):  # line comment
            j = s.find("\n")
            i = n if j == -1 else i + j
            out.append(" ")
        elif s[0] in "\"'":  # quoted string
            q, j, k = s[0], 1, len(s)
            while j < k:
                if s[j] == "\\":
                    j += 2
                    continue
                if s[j] == q:
                    break
                j += 1
            i += min(j + 1, k)
            out.append(' "" ')
        elif s.startswith("[["):  # long string
            j = s.find("]]", 2)
            if j == -1:
                errors.append("unterminated long string")
                i = n
            else:
                i += j + 2
            out.append(' "" ')
        else:
            out.append(s[0])
            i += 1
    return "".join(out)


TOKEN = re.compile(r"\b(function|if|do|repeat|end|until)\b")


def check_luau(path: Path) -> str:
    text = path.read_text(encoding="utf-8")
    code = strip_code(text)

    depth, min_depth = 0, 0
    for m in TOKEN.finditer(code):
        depth += 1 if m.group(1) in ("function", "if", "do", "repeat") else -1
        min_depth = min(min_depth, depth)
    if depth != 0:
        errors.append(f"{path.relative_to(ROOT)}: block depth ends at {depth} (min {min_depth})")
    elif min_depth < 0:
        errors.append(f"{path.relative_to(ROOT)}: block depth goes negative ({min_depth})")

    for a, b in (("(", ")"), ("[", "]"), ("{", "}")):
        if code.count(a) != code.count(b):
            errors.append(f"{path.relative_to(ROOT)}: unbalanced {a}{b} ({code.count(a)} vs {code.count(b)})")

    if re.search(r"(?<![.\w])wait\s*\(", text):
        errors.append(f"{path.relative_to(ROOT)}: legacy wait() call")
    if re.search(r"(?<![.\w])spawn\s*\(", text):
        errors.append(f"{path.relative_to(ROOT)}: legacy spawn() call")
    if re.search(r"=\s*if\b", code):
        errors.append(f"{path.relative_to(ROOT)}: Luau if-expression")
    for bad in ("TODO", "XXX", "FIXME", "待补充"):
        if bad in text:
            errors.append(f"{path.relative_to(ROOT)}: banned marker '{bad}'")
    return text


lua_files = sorted(p for p in ROOT.rglob("*.lua") if ".git" not in str(p))
texts = {p: check_luau(p) for p in lua_files}

# ---- contract lint: Config.* / Util.* members used vs defined ----
config_path = ROOT / "src/ReplicatedStorage/Shared/Config.lua"
util_path = ROOT / "src/ReplicatedStorage/Shared/Util.lua"


def members_of(path: Path, prefix: str):
    if not path.exists():
        return set()
    t = path.read_text(encoding="utf-8")
    return (set(re.findall(rf"{prefix}\.(\w+)\s*[=(]", t))
            | set(re.findall(rf"function\s+{prefix}\.(\w+)", t)))


cfg_defs = members_of(config_path, "Config")
util_defs = members_of(util_path, "Util")

for f, t in texts.items():
    if f in (config_path, util_path):
        continue
    code = strip_code(t)
    for m in set(re.findall(r"Config\.(\w+)", code)):
        if m not in cfg_defs:
            errors.append(f"{f.relative_to(ROOT)}: Config.{m} is not defined in Config.lua")
    for m in set(re.findall(r"Util\.(\w+)", code)):
        if m not in util_defs:
            errors.append(f"{f.relative_to(ROOT)}: Util.{m} is not defined in Util.lua")

# ---- JSON validity ----
try:
    json.loads((ROOT / "default.project.json").read_text(encoding="utf-8"))
except Exception as e:
    errors.append(f"default.project.json invalid JSON: {e}")

# ---- inventory ----
print("== FILE INVENTORY ==")
total = 0
for f in sorted(p for p in ROOT.rglob("*") if p.is_file() and ".git" not in str(p)):
    lines = len(f.read_text(encoding="utf-8", errors="replace").splitlines())
    total += lines
    print(f"  {f.relative_to(ROOT)}  ({lines} lines)")
print(f"  TOTAL: {total} lines, {len(lua_files)} lua files")

print("\n== CONTRACT ==")
print("Config members:", sorted(cfg_defs))
print("Util members  :", sorted(util_defs))

print("\n== RESULT ==")
if errors:
    print(f"ERRORS ({len(errors)}):")
    for e in errors:
        print("  [ERR]", e)
    sys.exit(1)
print("ALL CHECKS PASSED")
