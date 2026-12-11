#!/usr/bin/env python3
"""Paya localisation audit. Read-only. Finds user-visible English that bypasses translation.

Usage:  python3 tools/loc_audit.py [--top N] [--json out.json] [--min-sev LOW|MED|HIGH] [--file path]

Classes reported
  VERBATIM    Text(verbatim: "English")                       -> never translated
  FORMAT      String(format: "English", ...) not via Tr.f      -> never translated
  RETURN      return "English sentence" / ternary / assign    -> String, SwiftUI will not translate
  ARRAY       "English sentence", inside a [ ... ] list        -> String list shown later
  PARAM       title:/subtitle:/description:/message: "English" -> if the callee takes String, bypass
  NOTIF       content.title/body/subtitle = "English"          -> notification text
  NOKEY       Text/Label/Button/... "literal" with no catalog key (shows English)
  NOAZ        literal key exists in catalog but has no az value
  DYNTEXT     Text(x.rawValue) / Text(someString) of a String  -> verbatim at runtime (info)
  A11Y        accessibilityLabel/Hint with String variable     -> verbatim
Severity: HIGH = sentence (>=4 words) or VERBATIM/FORMAT/NOTIF, MED = 2-3 words, LOW = single word / DYNTEXT.
Heuristic scanner: expect some false positives (exercise names, keys). Fix by wrapping with Tr.t / Tr.f.
"""
import json, os, re, sys, argparse, collections

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIRS = ["Paya", "PayaWidgets", "PayaWatch Watch App", "PayaWatchComplications"]
CATALOGS = {"Paya": "Paya/Localizable.xcstrings", "PayaWatch Watch App": "PayaWatch Watch App/Localizable.xcstrings"}
SKIP_PARTS = ("build", "Tests", ".build", "DerivedData")

SPEC = re.compile(r"%(?:\d+\$)?[-+ 0#]*(?:\d+)?(?:\.\d+)?(?:l|ll|h|q)?[@dDiuUfFeEgGxXoOcCsSp]")

def norm_key(k):
    return SPEC.sub("%@", k.replace("%%", "§"))

def load_catalog(path):
    keys, noaz = set(), set()
    p = os.path.join(ROOT, path)
    if not os.path.exists(p):
        return keys, noaz
    d = json.load(open(p, encoding="utf-8")).get("strings", {})
    for k, v in d.items():
        n = norm_key(k)
        keys.add(n)
        loc = v.get("localizations", {})
        if "az" not in loc:
            noaz.add(n)
    return keys, noaz

CAT = {}
def catalog_for(file):
    scope = "PayaWatch Watch App" if file.startswith("PayaWatch Watch App") else "Paya"
    if scope not in CAT:
        CAT[scope] = load_catalog(CATALOGS[scope])
    return CAT[scope]

def lex_literals(line):
    """Yield (start, end, raw_inner, has_interp) for each single-line string literal."""
    i, n = 0, len(line)
    while i < n:
        c = line[i]
        if c == "/" and i + 1 < n and line[i + 1] == "/":
            return
        if c == '"':
            if line.startswith('"""', i):
                return
            j, depth, interp = i + 1, 0, False
            while j < n:
                ch = line[j]
                if ch == "\\" and j + 1 < n:
                    if line[j + 1] == "(" and depth == 0:
                        depth, interp, j = 1, True, j + 2
                        continue
                    j += 2
                    continue
                if depth:
                    if ch == "(":
                        depth += 1
                    elif ch == ")":
                        depth -= 1
                    elif ch == '"':  # nested literal inside interpolation: skip it
                        k = j + 1
                        while k < n and line[k] != '"':
                            k += 2 if line[k] == "\\" else 1
                        j = k
                    j += 1
                    continue
                if ch == '"':
                    yield i, j, line[i + 1:j], interp
                    break
                j += 1
            i = j + 1
            continue
        i += 1

def skeleton(raw):
    """Replace \\( ... ) interpolations with a placeholder; return plain text."""
    out, i, depth = [], 0, 0
    while i < len(raw):
        if raw.startswith("\\(", i) and depth == 0:
            depth = 1
            out.append("%@")
            i += 2
            continue
        if depth:
            if raw[i] == "(":
                depth += 1
            elif raw[i] == ")":
                depth -= 1
            i += 1
            continue
        if raw[i] == "\\" and i + 1 < len(raw):
            out.append({"n": "\n", "t": " ", '"': '"', "\\": "\\"}.get(raw[i + 1], raw[i + 1]))
            i += 2
            continue
        out.append(raw[i])
        i += 1
    return "".join(out)

def words(s):
    return re.findall(r"[A-Za-z][A-Za-z'’\-]{1,}", s.replace("%@", " "))

def english_like(s, min_words=2):
    w = words(s)
    if len(w) < min_words:
        return False
    if re.fullmatch(r"[a-z0-9_.\-/:#]+", s):  # identifier / path / key
        return False
    if re.search(r"\.(png|jpg|json|csv|swift|plist|mp3|m4a)\b|^https?://|^[#0-9A-Fa-f]{6,8}$", s):
        return False
    return True

UI_CALLS = r"(?:Text|Label|Button|Section|Toggle|Link|TextField|SecureField|Picker|Menu|Stepper|LabeledContent|DisclosureGroup|NavigationLink|ContentUnavailableView|ProgressView|Tab|TextEditor|Gauge|ShareLink|DatePicker)"
UI_MODS = r"(?:navigationTitle|accessibilityLabel|accessibilityHint|accessibilityValue|help|alert|confirmationDialog|navigationBarTitle|badge|prompt|sheetTitle)"
RX_UI = re.compile(r"(?:\b" + UI_CALLS + r"|\." + UI_MODS + r")\(\s*$")
RX_TR = re.compile(r"(?:Tr\.[tf]|String\(localized:|NSLocalizedString|LocalizedStringKey|LocalizedStringResource|String\(localized|Tr\.plural|L10n\.\w+)\(\s*$")
RX_PARAM = re.compile(r"\b(title|subtitle|description|message|caption|detail|headline|hint|placeholder|label|blurb|text|body|footer|header|insight|advice|tip|note|reason|summary|cta|buttonTitle|actionTitle|emptyTitle|emptyMessage|sublabel|unit)\s*:\s*$")
RX_NOTIF = re.compile(r"\b(?:content\.(?:title|body|subtitle)|\.title|\.body|\.subtitle)\s*=\s*$")
RX_RETURN = re.compile(r"(?:\breturn|\?|\bcase\s+[^:]*:|->|=|\bdefault:|\bin)\s*$|^\s*$|:\s*$")
EXCL_LINE = re.compile(r"print\(|Logger|logger\.|os_log|NSLog|\.systemName|systemImage|Image\(|Color\(hex|URL\(|forKey|UserDefaults|AppStorage|SceneStorage|assert|fatalError|precondition|#Preview|#if DEBUG|identifier:|\.tag\(|CodingKeys|accessibilityIdentifier|NotificationCenter|Notification\.Name|\.sf\(|symbol|SF Symbol|\.font\(|Font\.|UIFont|systemImage:|icon:|\bkey:|\bid:|rawValue ==|== \"|!= \"|case \"|\.contains\(\"|hasPrefix|hasSuffix|\.split|components\(|separatedBy|replacingOccurrences|Calendar|DateFormatter|dateFormat|\.localizedStringWithFormat")

def classify(file, rel_lines):
    findings = []
    cat_keys, cat_noaz = catalog_for(file)
    in_debug = 0
    for ln, line in enumerate(rel_lines, 1):
        s = line.strip()
        if s.startswith("//") or s.startswith("///") or s.startswith("*") or s.startswith("/*"):
            continue
        if re.match(r"#if\s+DEBUG", s):
            in_debug += 1
        elif s.startswith("#endif") and in_debug:
            in_debug -= 1
        if in_debug:
            continue
        lits = list(lex_literals(line))
        if not lits:
            if re.search(r"Text\(\s*[A-Za-z_][\w.]*\.rawValue\s*\)", line):
                findings.append((ln, "DYNTEXT", "LOW", line.strip()[:110], None))
            continue
        if re.search(r"Text\(\s*[A-Za-z_][\w.]*\.rawValue\s*\)", line):
            findings.append((ln, "DYNTEXT", "LOW", line.strip()[:110], None))
        for (a, b, raw, interp) in lits:
            pre = line[:a].rstrip()
            sk = skeleton(raw)
            txt = sk
            if not words(txt):
                continue
            if RX_TR.search(pre):
                continue
            if "Tr.t(" in pre[-12:] or "Tr.f(" in pre[-12:]:
                continue
            ex = EXCL_LINE.search(line)
            nw = len(words(txt))
            sev = "HIGH" if nw >= 4 else ("MED" if nw >= 2 else "LOW")
            tr_wrapped = False
            # Text(verbatim:
            if re.search(r"Text\(verbatim:\s*$", pre):
                if english_like(txt, 1) and not re.fullmatch(r"[\W\d_]*", txt):
                    findings.append((ln, "VERBATIM", "HIGH" if nw >= 2 else "MED", raw[:110], norm_key(txt) in cat_keys))
                continue
            if re.search(r"String\(format:\s*$", pre):
                if english_like(txt, 2):
                    findings.append((ln, "FORMAT", "HIGH", raw[:110], norm_key(txt) in cat_keys))
                continue
            if RX_UI.search(pre):
                # SwiftUI auto-localises this. Check the catalog.
                if not english_like(txt, 1) or re.fullmatch(r"[\W\d_%@]*", txt):
                    continue
                k = norm_key(txt)
                if k not in cat_keys and nw >= 1 and not re.fullmatch(r"[A-Z0-9 ]{1,3}", txt):
                    findings.append((ln, "NOKEY", "HIGH" if nw >= 4 else "MED", raw[:110], False))
                elif k in cat_noaz:
                    findings.append((ln, "NOAZ", "MED", raw[:110], True))
                continue
            if RX_NOTIF.search(pre) and english_like(txt, 1):
                findings.append((ln, "NOTIF", "HIGH", raw[:110], norm_key(txt) in cat_keys))
                continue
            if ex:
                continue
            if RX_PARAM.search(pre) and english_like(txt, 1) and (nw >= 2 or txt[:1].isupper()):
                findings.append((ln, "PARAM", sev, raw[:110], norm_key(txt) in cat_keys))
                continue
            # return / ternary / assignment / array element with sentence-like text
            tail = line[b + 1:].strip()
            is_arr = (s.startswith('"') and (tail.startswith(",") or tail == "" or tail.startswith("]")))
            if english_like(txt, 2) and (RX_RETURN.search(pre) or pre.endswith(("+", "(", ",", "[")) or is_arr):
                # skip plain args of non-UI function calls with few words
                cls = "ARRAY" if is_arr else "RETURN"
                if pre.endswith("(") and nw < 3:
                    continue
                if re.search(r"[A-Za-z_]\w*\(\s*$", pre) and not re.search(r"(?:return|\?|:|=)\s*\w*\(\s*$", pre) and nw < 4:
                    continue
                findings.append((ln, cls, sev, raw[:110], norm_key(txt) in cat_keys))
    return findings

def iter_files(only=None):
    if only:
        yield only
        return
    for d in DIRS:
        base = os.path.join(ROOT, d)
        for dp, dn, fn in os.walk(base):
            dn[:] = [x for x in dn if not any(x.startswith(p) for p in SKIP_PARTS)]
            for f in fn:
                if f.endswith(".swift"):
                    yield os.path.relpath(os.path.join(dp, f), ROOT)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--top", type=int, default=40)
    ap.add_argument("--json")
    ap.add_argument("--min-sev", default="LOW")
    ap.add_argument("--file")
    ap.add_argument("--details", action="store_true", help="print every finding")
    a = ap.parse_args()
    order = {"LOW": 0, "MED": 1, "HIGH": 2}
    allf = {}
    for rel in iter_files(a.file):
        try:
            lines = open(os.path.join(ROOT, rel), encoding="utf-8", errors="replace").read().split("\n")
        except OSError:
            continue
        f = [x for x in classify(rel, lines) if order[x[2]] >= order[a.min_sev]]
        if f:
            allf[rel] = f
    bycls = collections.Counter()
    for rel, f in allf.items():
        for x in f:
            bycls[x[1]] += 1
    print("Findings by class:", dict(bycls), "total", sum(bycls.values()))
    score = lambda f: sum({"HIGH": 3, "MED": 2, "LOW": 1}[x[2]] for x in f)
    ranked = sorted(allf.items(), key=lambda kv: -score(kv[1]))
    print(f"\nTop {a.top} files (score = 3*HIGH + 2*MED + LOW; n = findings; wrap = already in catalog)")
    for rel, f in ranked[:a.top]:
        wrap = sum(1 for x in f if x[4])
        print(f"{score(f):5d} n={len(f):3d} wrap={wrap:3d}  {rel}")
    if a.details or a.file:
        for rel, f in ranked:
            for ln, cls, sev, txt, incat in f:
                print(f"{rel}:{ln}: [{cls}/{sev}{'/catalog' if incat else ''}] {txt}")
    if a.json:
        out = {rel: [dict(line=x[0], cls=x[1], sev=x[2], text=x[3], in_catalog=x[4]) for x in f] for rel, f in allf.items()}
        json.dump(out, open(a.json, "w"), ensure_ascii=False, indent=1)
        print("wrote", a.json)

if __name__ == "__main__":
    main()
