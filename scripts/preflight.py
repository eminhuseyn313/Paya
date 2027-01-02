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
    # Jan 2 2027: 3 TestFlight crashes (build 1016) in installTap with a stale/empty mic format (SIGABRT).
    (r'\.installTap\(', 'throws an uncatchable exception on a bad format: check it with AudioTapFormat first, then mark the line preflight-ok'),
]
files = [f for f in glob.glob(os.path.join(ROOT, '**/*.swift'), recursive=True)
         if '/PayaWatch' not in f and '/build/' not in f and '/tools/' not in f]
for f in files:
    for n, line in enumerate(open(f, encoding='utf-8', errors='ignore'), 1):
        if 'preflight-ok' in line or line.strip().startswith('//'): continue
        for pat, why in BANNED:
            if re.search(pat, line): fail(f"{os.path.relpath(f, ROOT)}:{n}  {why}\n      {line.strip()[:100]}")

# 2a. Jan 2 2027 crash sweep: a function that takes setIndex and reads sets[setIndex] must check the index first
# (a set row can keep an old index after the lock screen, the Watch or an undo changed the list).
print("2a. Set index checks")
for f in files:
    src = open(f, encoding='utf-8', errors='ignore').read()
    for m in re.finditer(r'\n\s*(?:@\w+\s+)*(?:private |fileprivate |static |nonisolated |mutating )*func (\w+)\([^)]*setIndex: Int[^)]*\)[^{]*\{', src):
        i, depth = m.end(), 1
        while i < len(src) and depth > 0:
            depth += (src[i] == '{') - (src[i] == '}'); i += 1
        body = src[m.end():i]
        if re.search(r'sets\[setIndex\]', body) and 'indices.contains(setIndex)' not in body and 'preflight-ok' not in body:
            fail(f"{os.path.relpath(f, ROOT)}:{src[:m.start()].count(chr(10)) + 2}  {m.group(1)} reads sets[setIndex] without checking the index")

# 2c. Jan 2 2027 (Emin: Hyperextension disappeared): names he asked to keep must not be hidden as duplicates,
# and every kept copy must exist in the catalog (exercises.json or SupplementalExercises.swift).
print("2c. Library names stay visible")
dup = open(os.path.join(ROOT, 'Paya/ExerciseDuplicates.swift'), encoding='utf-8').read()
removed = dict(re.findall(r'^\s*"([^"]+)":\s*"([^"]+)",', dup.split('static let mustStayVisible')[0], re.M))
keep = re.findall(r'^\s*"([^"]+)",\s*//', dup.split('static let mustStayVisible')[1].split('= [', 1)[1].split(']')[0], re.M)
if not keep: fail("could not read ExerciseDuplicates.mustStayVisible")
catalog = {e['name'].lower() for e in json.load(open(os.path.join(ROOT, 'exercises.json'), encoding='utf-8'))}
catalog |= {n.lower() for n in re.findall(r'name:\s*"([^"]+)"', open(os.path.join(ROOT, 'Paya/SupplementalExercises.swift'), encoding='utf-8').read())}
for k in keep:
    if k.lower() in removed: fail(f"ExerciseDuplicates hides {k!r}, which Emin asked to keep")
    if k.lower() not in catalog: fail(f"{k!r} (must stay visible) is not in the exercise catalog")
for r, k in removed.items():
    if k.lower() not in catalog: fail(f"hidden {r!r} points to {k!r}, which is not in the catalog (its history would open nothing)")

# 2b. App Store automatic rejections (Jan 2 2027: 1.0 rejected, 2.5.1, Screen Time APIs without entitlement)
print("2b. App Store rejection patterns")
every = [f for f in glob.glob(os.path.join(ROOT, '**/*.swift'), recursive=True) if '/build/' not in f and '/tools/' not in f]
SCREEN_TIME = r'\bimport\s+(FamilyControls|ManagedSettings|ManagedSettingsUI|DeviceActivity)\b'
for f in every:
    text = open(f, encoding='utf-8', errors='ignore').read()
    gated = '#if PAYA_FAMILY_CONTROLS' in text
    for n, line in enumerate(text.splitlines(), 1):
        if 'preflight-ok' in line or line.strip().startswith('//'): continue
        rel = os.path.relpath(f, ROOT)
        if re.search(r'App-[Pp]refs:|prefs:root', line):
            fail(f"{rel}:{n}  private Settings link (Apple 2.5.1): use UIApplication.openSettingsURLString")
        if re.search(r'canImport\((FamilyControls|ManagedSettings|DeviceActivity)\)', line):
            fail(f"{rel}:{n}  Screen Time API compiled in without Apple's Family Controls entitlement: use #if PAYA_FAMILY_CONTROLS")
        if re.search(SCREEN_TIME, line) and not gated:
            fail(f"{rel}:{n}  Screen Time API import outside #if PAYA_FAMILY_CONTROLS (Apple rejects it without the entitlement)")
pbx = open(os.path.join(ROOT, 'Paya.xcodeproj/project.pbxproj'), encoding='utf-8', errors='ignore').read()
ents = ''.join(open(e, encoding='utf-8', errors='ignore').read() for e in glob.glob(os.path.join(ROOT, '**/*.entitlements'), recursive=True))
if re.search(r'(FamilyControls|ManagedSettings|DeviceActivity)\.framework', pbx):
    fail("project links a Screen Time framework (Apple 2.5.1 without the Family Controls entitlement)")
if 'PAYA_FAMILY_CONTROLS' in pbx and 'com.apple.developer.family-controls' not in ents.replace('com.apple.developer.family-controls intentionally', ''):
    fail("PAYA_FAMILY_CONTROLS is on but no entitlement file has com.apple.developer.family-controls")

# 2d. Known open issues, reported as warnings until fixed (do not fail the push).
# Jan 2 2027 expert review: share numbers. The share design waits on Emin's picks, so these stay listed here.
print("2d. Known share-number issues (warnings)")
warn = 0
for f in sorted(glob.glob(os.path.join(ROOT, 'Paya/ShareCard*.swift'))):
    for n, line in enumerate(open(f, encoding='utf-8', errors='ignore'), 1):
        if '.formatted()' in line and 'preflight-ok' not in line:
            warn += 1
print(f"  ! {warn} share numbers use .formatted(): phone region separators, not the app language")
ssd = open(os.path.join(ROOT, 'Paya/SessionSummaryData.swift'), encoding='utf-8').read()
if 'durationMinutes * 60' in ssd:
    print("  ! share duration comes from whole saved minutes (durationMinutes * 60): seconds are lost without a Watch workout")
lec = open(os.path.join(ROOT, 'Paya/LiftEquivalentCard.swift'), encoding='utf-8').read()
if 'num1(r.ratio)' in lec:
    print("  ! lift comparisons under 10 show a decimal count (\"2.3 tractors\")")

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
