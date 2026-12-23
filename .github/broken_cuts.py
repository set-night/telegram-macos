import pathlib, re, subprocess
tests = pathlib.Path("Tests/LoomDesktopTests")
keep = {"TextCutsTests.swift", "SecretTextTests.swift", "TypesetterTests.swift"}
for file in tests.rglob("*.swift"):
    if file.name not in keep: file.unlink()
path = pathlib.Path("Sources/LoomDesktop/TextShaper.swift")
source = path.read_text()
same = "lhs.face == rhs.face && lhs.italic == rhs.italic && lhs.kern == rhs.kern && lhs.attachment == rhs.attachment && lhs.gap == rhs.gap\n"
text = "                && lhs.text.utf8.elementsEqual(rhs.text.utf8)\n        }\n    }\n\n    static let capacity = 16384"
joins = "face == other.face && italic == other.italic && kern == other.kern && attachment == nil && other.attachment == nil && gap == 0 && other.gap == 0\n"
equal = "        static func == (lhs: Self, rhs: Self) -> Bool {\n            lhs.face == rhs.face && lhs.italic"
hashed = "        func hash(into hasher: inout Hasher) { hasher.combine(text) }\n\n" + equal
style = "italic: piece.italic, kern: piece.kern, attachment: piece.attachment, gap: piece.gap"
rotation = "        if held + cut.text.length > Self.capacity { (known, kept, held) = ([:], known, 0) }\n"
cases = [("control: the hash holds only the text", [(equal, hashed)], False)]
begin = "        static func == (lhs: Self, rhs: Self) -> Bool {\n            "
for field in ("face", "italic", "kern", "attachment", "gap"):
    left = " && ".join(t for t in same.strip().split(" && ") if t != f"lhs.{field} == rhs.{field}") + "\n"
    cases.append((f"key without {field}", [(begin + same, "        func hash(into hasher: inout Hasher) { hasher.combine(text) }\n\n" + begin + left)], True))
cases.append(("key compares text by characters", [(text, text.replace("lhs.text.utf8.elementsEqual(rhs.text.utf8)", "lhs.text == rhs.text"))], True))
terms = joins.strip().split(" && ")
for name, gone in [("face", {0}), ("italic", {1}), ("kern", {2}), ("attachment of the first", {3}), ("attachment of the second", {4}), ("both attachments", {3, 4}),
                   ("gap of the first", {5}), ("gap of the second", {6}), ("both gaps", {5, 6})]:
    cases.append((f"joins spans without looking at {name}", [(joins, " && ".join(t for i, t in enumerate(terms) if i not in gone) + "\n")], True))
for a, b in [("italic: piece.italic", "italic: false"), ("kern: piece.kern", "kern: 0"), ("attachment: piece.attachment", "attachment: nil"), ("gap: piece.gap", "gap: 0")]:
    cases.append((f"cuts with {b}", [(style, style.replace(a, b))], True))
cases += [
    ("keeps secret text", [("        guard shaper.remembers else { return make(pieces) }\n", "")], True),
    ("keeps text of any length", [("        guard cut.text.length <= Self.capacity / 4 else { return cut }\n", "")], True),
    ("never lets go of a generation", [(rotation, "")], True),
    ("counts on after a generation", [(rotation, rotation.replace("([:], known, 0)", "([:], known, held)"))], True),
]

def run():
    built = subprocess.run(["swift", "build", "--build-tests"], capture_output=True, text=True, errors="replace")
    if built.returncode: return "NOT BUILT", [l for l in (built.stdout + built.stderr).splitlines() if "error:" in l][:4]
    try: done = subprocess.run(["swift", "test", "--skip-build", "--filter", "TextCutsTests|SecretTextTests"], capture_output=True, text=True, errors="replace", timeout=600)
    except subprocess.TimeoutExpired: return "CAUGHT", ["does not end"]
    out = done.stdout + done.stderr
    failed = sorted(set(re.findall(r"Test Case '([\w.]+)' failed", out)))
    total = re.findall(r"Executed (\d+) tests, with", out)
    if done.returncode == 0: return "PASSED", [f"{total[-1]} tests" if total else "no count"]
    return "CAUGHT", failed or [f"stops with {done.returncode}"]

word, detail = run()
print("UNCHANGED TextCuts", word, *detail, flush=True)
bad = word != "PASSED"
if bad: raise SystemExit(1)
for name, edits, wrong in cases:
    broken = source
    for old, new in edits:
        assert broken.count(old) == 1, (name, broken.count(old), old)
        broken = broken.replace(old, new)
    path.write_text(broken)
    word, detail = run()
    bad |= word != ("CAUGHT" if wrong else "PASSED")
    print("BROKEN TextCuts" if wrong else "CONTROL TextCuts", {"PASSED": "SURVIVED" if wrong else "PASSED"}.get(word, word), "|", name, "|", *detail, flush=True)
path.write_text(source)
raise SystemExit(bad)
