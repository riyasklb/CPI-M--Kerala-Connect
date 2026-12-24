#!/usr/bin/env python3
"""Copies the app's Malayalam lists to the server function send-push.

Reads lib/l10n (ml_notices, ml_endings, ml_strings) and writes
supabase/functions/send-push/malayalam_data.ts. Run it after changing any of
those lists, then deploy send-push:

    python3 tools/push_malayalam/build.py
"""
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
L10N = ROOT / "lib" / "l10n"
OUT = ROOT / "supabase" / "functions" / "send-push" / "malayalam_data.ts"

STRING = r"r?(?:'((?:\\.|[^'\\])*)'|\"((?:\\.|[^\"\\])*)\")"


def unquote(m, a, b):
    s = m.group(a) if m.group(a) is not None else m.group(b)
    return s.replace("\\'", "'").replace('\\"', '"').replace("\\$", "$")


def table(text, name):
    """The entries of `... name = { 'a': 'b', ... };`"""
    m = re.search(r"\b%s = (?:const )?\{(.*?)\n\};" % re.escape(name), text, re.S)
    if not m:
        raise SystemExit(f"{name} not found")
    body = re.sub(r"^\s*//.*$", "", m.group(1), flags=re.M)
    pairs = re.compile(STRING + r"\s*:\s*" + STRING)
    out = {unquote(p, 1, 2): unquote(p, 3, 4) for p in pairs.finditer(body)}
    left = re.sub(r"[\s,]", "", pairs.sub("", body))
    if left:
        raise SystemExit(f"{name}: could not read {left[:80]}")
    return out


def rule(text, name):
    m = re.search(r"\b%s\s*=\s*RegExp\(r'([^']*)'\)" % re.escape(name), text)
    if not m:
        raise SystemExit(f"rule {name} not found")
    return m.group(1)


notices = (L10N / "ml_notices.dart").read_text("utf8")
endings = (L10N / "ml_endings.dart").read_text("utf8")
strings = (L10N / "ml_strings.dart").read_text("utf8")

letters = re.search(r"_letterNames = \{([^}]*)\}", endings).group(1)
data = {
    "exact": table(notices, "noticeExact"),
    "patterns": table(notices, "noticePatterns"),
    "units": table(notices, "noticeUnits"),
    "months": table(notices, "noticeMonths"),
    "shortMonths": table(notices, "noticeShortMonths"),
    "days": table(notices, "noticeDays"),
    "words": table(strings, "_words"),
    "chillu": table(endings, "_chillu"),
    "fullMonth": table(endings, "_fullMonth"),
    "fixed": table(endings, "_fixed"),
    "letterNames": re.findall(r"'([^']+)'", letters),
    "endingRules": {k: rule(endings, "_" + k)
                    for k in ("manyRe", "manyL", "personUr", "placeM", "placeT", "placeTi")},
}
OUT.write_text(
    "// Written by tools/push_malayalam/build.py from lib/l10n. Do not edit here.\n"
    "// deno-lint-ignore-file\n"
    "type Dict = Record<string, string>;\n"
    "export const D: {\n"
    "  exact: Dict; patterns: Dict; units: Dict; months: Dict; shortMonths: Dict; days: Dict;\n"
    "  words: Dict; chillu: Dict; fullMonth: Dict; fixed: Dict; letterNames: string[]; endingRules: Dict;\n"
    "} = " + json.dumps(data, ensure_ascii=False, indent=1) + ";\n",
    "utf8",
)
print(f"{len(data['exact'])} texts, {len(data['patterns'])} patterns, {len(data['words'])} names -> {OUT.relative_to(ROOT)}")
