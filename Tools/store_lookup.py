# Read-only helper: show what the wallpaper store recorded for a given image path (newest entries first).
import plistlib, os, sys, urllib.parse

target = os.path.abspath(sys.argv[1])
store = plistlib.load(open(os.path.expanduser("~/Library/Application Support/com.apple.wallpaper/Store/Index.plist"), "rb"))
hits = []

def visit(where, entry):
    desk = entry.get("Desktop")
    if not desk:
        return
    content = desk["Content"]
    for ch in content["Choices"]:
        cfg = plistlib.loads(ch["Configuration"])
        url = urllib.parse.unquote(cfg.get("url", {}).get("relative", ""))
        if url.replace("file://", "") != target:
            continue
        opts = plistlib.loads(content["EncodedOptionValues"]).get("values", {}) if content.get("EncodedOptionValues") else {}
        hits.append((desk.get("LastSet"), where, ch["Provider"], opts))

for sid, sp in store.get("Spaces", {}).items():
    if "Default" in sp:
        visit(f"space {sid[:8]} default", sp["Default"])
    for did, d in sp.get("Displays", {}).items():
        visit(f"space {sid[:8]} display {did[:8]}", d)
for did, d in store.get("Displays", {}).items():
    visit(f"display {did[:8]}", d)

hits.sort(key=lambda h: h[0], reverse=True)
for last, where, prov, opts in hits[:4]:
    print(last, where, prov)
    print("   ", opts)
if not hits:
    print("no entries for", target)
