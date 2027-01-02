#!/usr/bin/env python3
"""Runs on Xcode Cloud after the UI tests. Names every exported screenshot after the test step that took it
(raw/manifest.json from `xcresulttool export attachments`), and writes index.md: pass/fail per test plus the
picture list. Usage: collect.py <run folder with raw/ inside>"""
import json, os, re, shutil, sys

run = sys.argv[1]
raw, shots = os.path.join(run, "raw"), os.path.join(run, "shots")
os.makedirs(shots, exist_ok=True)
names = []
try:
    manifest = json.load(open(os.path.join(raw, "manifest.json")))
except Exception:
    manifest = []
for test in manifest:
    for a in test.get("attachments", []):
        src = os.path.join(raw, a.get("exportedFileName", ""))
        if not os.path.isfile(src):
            continue
        human = a.get("suggestedHumanReadableName") or os.path.basename(src)
        human = re.sub(r"_\d+_[0-9A-F-]{36}", "", human)          # drop Xcode's uuid suffix
        safe = re.sub(r"[^A-Za-z0-9 ._>-]+", "", human).strip().replace(" ", "_")
        if not safe.lower().endswith((".png", ".jpg", ".jpeg", ".heic")):
            safe += os.path.splitext(src)[1] or ".png"
        dst = os.path.join(shots, safe)
        n = 2
        while os.path.exists(dst):
            base, ext = os.path.splitext(safe); dst = os.path.join(shots, f"{base}_{n}{ext}"); n += 1
        shutil.copy(src, dst)
        names.append(os.path.basename(dst))

results = []
def walk(node):
    if isinstance(node, dict):
        if node.get("nodeType") == "Test Case":
            results.append((node.get("name", "?"), node.get("result", "?"),
                            [c.get("name", "") for c in node.get("children", []) if c.get("nodeType") == "Failure Message"]))
        for v in node.values():
            walk(v)
    elif isinstance(node, list):
        for v in node:
            walk(v)
try:
    walk(json.load(open(os.path.join(run, "tests.json"))))
except Exception:
    pass

with open(os.path.join(run, "index.md"), "w") as f:
    f.write(f"# UI test run {os.path.basename(run)}\n\n")
    for name, result, msgs in results:
        f.write(f"- {result}: {name}\n")
        for m in msgs:
            f.write(f"  - {m}\n")
    f.write(f"\n{len(names)} screenshots in shots/\n")
    for n in sorted(names):
        f.write(f"- {n}\n")
print(f"collected {len(names)} screenshots, {len(results)} tests")
