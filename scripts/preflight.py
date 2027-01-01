#!/usr/bin/env python3
"""Paya preflight: run before every push. Catches the mistakes that crashed or froze the app.
Usage:  python3 scripts/preflight.py        (exit code 1 = problems found)
Checks:
 1. Translations: every %@ / %lld in Localizable.xcstrings must fit the English text (a wrong one crashed the share poster).
 2. Banned crash patterns in Swift code (see BANNED below). Add '// preflight-ok: reason' on a line to allow it.
 3. Swift syntax of every changed file (needs swiftc; skipped if missing).
"""
import json, re, subprocess, sys, os, glob
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
bad = 0
def fail(msg):
    global bad; bad += 1; print("  ✗", msg)

# 1. translations
print("1. Translation format specifiers")
spec = re.compile(r'%(?:(\d+)\$)?(?:\.\d+|\d+)?(?:ll|l)?([@dfsiuD])')
cls = lambda c: 'i' if c in 'dDiu' else c
d = json.load(open(os.path.join(ROOT, 'Paya/Localizable.xcstrings'), encoding='utf-8'))
for k, v in d['strings'].items():
    src = [(m.group(1), m.group(2)) for m in spec.finditer(k.replace('%%', '\0\0'))]
    if not src: continue
    for lang, l in v.get('localizations', {}).items():
        su = l.get('stringUnit')
        if not su: continue
        ts = [(m.group(1), m.group(2)) for m in spec.finditer(su['value'].replace('%%', '\0\0'))]
        ok = len(ts) <= max(len(src), 4)
        for i, (p, c) in enumerate(ts):
            idx = int(p) - 1 if p else i
            if idx >= len(src):
                # positional extra args are allowed only when written with N$
                ok = ok and p is not None
            elif cls(c) != cls(src[idx][1]): ok = False
        if not ok: fail(f"[{lang}] {k[:60]!r} -> {su['value'][:70]!r}")

# 2. banned patterns
print("2. Banned crash patterns")
BANNED = [
    (r'Dictionary\(uniqueKeysWithValues:', 'traps on a duplicate key: use Dictionary(_, uniquingKeysWith:)'),
    (r'\btry!', 'crashes on error: use try? or do/catch'),
    (r'\bfatalError\(', 'kills the app: show an error instead'),
    (r'\.first!|\.last!|\.max\(\)!|\.min\(\)!', 'force unwrap of a maybe-empty list'),
    (r'DispatchQueue\.main\.sync', 'can deadlock the main thread'),
    (r'\.sync\s*\{[^}]*MPMusic', 'Music player blocks: keep it off the main thread'),
    (r'Thread\.sleep|usleep\(', 'blocks the thread (freeze)'),
    # Dec 30 (Emin 6A ③): meal rows showed SF symbols (black oval for eggs). Meals use MealIcon.emoji(for:).
    (r'NutritionE2\.icon\(for:', "meal rows use the food's own emoji: MealIcon.emoji(for:)"),
    # Jan 1 2027: recentPRs(...).first can be a volume record, shown as a weight ("2760.0 kg").
    (r'recentPRs\([^)]*\)\.first', 'can pick a volume record: use ProgressAnalytics.headlinePR'),
]
files = [f for f in glob.glob(os.path.join(ROOT, '**/*.swift'), recursive=True)
         if '/PayaWatch' not in f and '/build/' not in f and '/tools/' not in f]
for f in files:
    for n, line in enumerate(open(f, encoding='utf-8', errors='ignore'), 1):
        if 'preflight-ok' in line or line.strip().startswith('//'): continue
        for pat, why in BANNED:
            if re.search(pat, line): fail(f"{os.path.relpath(f, ROOT)}:{n}  {why}\n      {line.strip()[:100]}")

# 3. syntax of changed files
print("3. Swift syntax of changed files")
swiftc = os.environ.get('SWIFTC') or 'swiftc'
try:
    changed = subprocess.run(['git', 'diff', '--name-only', 'origin/HEAD...HEAD'], cwd=ROOT, capture_output=True, text=True).stdout.split()
    changed += subprocess.run(['git', 'diff', '--name-only'], cwd=ROOT, capture_output=True, text=True).stdout.split()
    for f in sorted(set(c for c in changed if c.endswith('.swift') and os.path.exists(os.path.join(ROOT, c)))):
        r = subprocess.run([swiftc, '-parse', os.path.join(ROOT, f)], capture_output=True, text=True)
        if 'error' in r.stderr: fail(f"{f}: {r.stderr.splitlines()[0][:120]}")
except FileNotFoundError:
    print("  (swiftc not found, skipped)")

print("\nPREFLIGHT:", "OK" if not bad else f"{bad} problem(s)")
sys.exit(1 if bad else 0)
