#!/usr/bin/env python3
"""Which texts of the app a language still lacks. Run it from ios/ after changing any words:  scripts/words.py

The compiler lists every text the code says (about a minute, nothing is built or installed). Each must be in the folder
of every language, Resources/Languages/CODE.lproj for the app and its card on the Lock Screen, CursiveWatch/Languages/CODE.lproj
for the watch: a text that is missing there stays English. New words go into every folder, by hand or by asking your Claude for the
translations, with the same holes (%@, %lld) as the English."""
import collections, glob, json, os, plistlib, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORE = [f"{HERE}/Cursive/Core/{f}.swift" for f in ("WatchTalk", "WristOuting", "Tracking", "Workout", "Tongue")]
PARTS = {
    "app": ("iphonesimulator", "arm64-apple-ios26.0-simulator", glob.glob(f"{HERE}/Cursive/**/*.swift", recursive=True), f"{HERE}/Cursive/Resources/Languages"),
    "card": ("iphonesimulator", "arm64-apple-ios26.0-simulator", [f"{HERE}/Cursive/Activity/OutingActivity.swift", f"{HERE}/Cursive/Core/Tongue.swift", *glob.glob(f"{HERE}/CursiveWidgets/*.swift")], f"{HERE}/Cursive/Resources/Languages"),
    "watch": ("watchsimulator", "arm64-apple-watchos26.0-simulator", CORE + glob.glob(f"{HERE}/CursiveWatch/*.swift"), f"{HERE}/CursiveWatch/Languages"),
}
# Signs and numbers need no translation.
PLAIN = {"", "/", "0", "1", "Cursive", "%@", "%lld", "%@%@%@", "%@, %@", "%@, %@, %@", "%@ · %@", "%@ %@", "%@: %@", "+%lld", "%lld×"}


def said(sdk, target, files):
    """The texts of these files and where each stands, from the compiler."""
    with tempfile.TemporaryDirectory() as d:
        os.mkdir(d + "/texts")
        out = {"": {"swift-dependencies": d + "/all.swiftdeps"}}
        out.update({f: {"object": f"{d}/{os.path.basename(f)[:-6]}.o"} for f in files})
        json.dump(out, open(d + "/map.json", "w"))
        run = subprocess.run(["xcrun", "--sdk", sdk, "swiftc", "-c", "-module-name", "Cursive", "-target", target, "-swift-version", "6", "-Onone",
                              "-parse-as-library", "-enable-batch-mode", "-j8", "-output-file-map", d + "/map.json",
                              "-emit-localized-strings", "-emit-localized-strings-path", d + "/texts", *files], cwd=d, capture_output=True, text=True)
        if run.returncode:
            sys.exit("The code does not compile:\n" + "\n".join(l for l in run.stderr.splitlines() if "error:" in l))
        keys = collections.OrderedDict()
        for f in sorted(glob.glob(d + "/texts/*.stringsdata")):
            data = json.load(open(f))
            for rows in data.get("tables", {}).values():
                for r in rows:
                    keys.setdefault(r["key"], f"{os.path.relpath(data['source'], HERE)}:{r['location']['startingLine']}")
        return keys


def has(folder):
    """The texts a language has: plain ones and counted ones."""
    plain = subprocess.run(["plutil", "-convert", "xml1", "-o", "-", folder + "/Localizable.strings"], capture_output=True).stdout
    counted = folder + "/Localizable.stringsdict"
    return set(plistlib.loads(plain)) | (set(plistlib.load(open(counted, "rb"))) if os.path.exists(counted) else set())


wrong = False
for part, (sdk, target, files, home) in PARTS.items():
    texts, lacks = said(sdk, target, files), collections.OrderedDict()
    folders = sorted(glob.glob(home + "/*.lproj"))
    for folder in folders:
        code = os.path.basename(folder)[:-6]
        for key in set(texts) - PLAIN - has(folder):
            # Only what people type is left out of the English folders: the code knows the English words itself.
            if not (code.startswith("en") and key.endswith("##typed")):
                lacks.setdefault(key, []).append(code)
    for key, codes in sorted(lacks.items(), key=lambda x: texts[x[0]]):
        print(f"{texts[key]}\n  {key!r}\n  missing in {'every language' if len(codes) == len(folders) else ' '.join(codes)}")
    print(f"{part}: {len(texts)} texts, {len(folders)} languages, {len(lacks)} texts to translate")
    wrong = wrong or bool(lacks)
sys.exit(wrong)
