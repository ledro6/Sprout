"""Fresh simulators only. Keep screenshots and device identifiers for review."""
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import time
import sys

OUT = Path("screens")
APP = Path("build/Build/Products/Personal-iphonesimulator/Sprout.app")
WATCH = APP / "Watch/SproutWatch.app"

# A representative for each distinct phone width/height, plus iPad compatibility.
PHONES = [
    ("SE", ["iPhone SE (3rd generation)", "iPhone SE (2nd generation)"]),
    ("mini", ["iPhone 13 mini", "iPhone 12 mini"]),
    ("XR", ["iPhone 11", "iPhone XR"]),
    ("regular", ["iPhone 16e", "iPhone 14", "iPhone 13"]),
    ("island", ["iPhone 16", "iPhone 15", "iPhone 14 Pro"]),
    ("pro", ["iPhone 17 Pro", "iPhone 16 Pro"]),
    ("air", ["iPhone Air", "iPhone 17 Air"]),
    ("plus", ["iPhone 16 Plus", "iPhone 15 Plus", "iPhone 14 Pro Max"]),
    ("max", ["iPhone 17 Pro Max", "iPhone 16 Pro Max"]),
]


def sim(*args, timeout=100):
    run = subprocess.run(["xcrun", "simctl", *args], capture_output=True,
                         timeout=timeout, text=True)
    if run.returncode:
        raise RuntimeError((run.stderr or run.stdout).strip()[:450])
    return run.stdout.strip()


def runtime(platform):
    all_runtimes = json.loads(sim("list", "runtimes", "-j"))["runtimes"]
    available = [r for r in all_runtimes if r["isAvailable"]
                 and r["name"].startswith(platform + " 26")]
    if not available:
        available = [r for r in all_runtimes if r["isAvailable"]
                     and r["name"].startswith(platform + " ")
                     and int(r["version"].split(".")[0]) >= 26]
    if not available:
        raise RuntimeError(f"No {platform} runtime 26 or newer")
    rt = max(available, key=lambda r: tuple(map(int, r["version"].split("."))))
    types = {t["name"]: t["identifier"] for t in rt.get("supportedDeviceTypes", [])}
    if not types:
        types = {t["name"]: t["identifier"] for t in json.loads(
            sim("list", "devicetypes", "-j"))["devicetypes"]}
    return rt["identifier"], types


def select(types, watch):
    if watch:
        for size in (40, 41, 42, 44, 45, 46, 49):
            names = [name for name in types if name.startswith("Apple Watch")
                     and re.search(rf"\b{size}\s*mm", name)]
            yield f"watch{size}", list(reversed(names))
        return
    yield from PHONES
    for name in types:
        if name.startswith("iPhone") and ("Duo" in name or "Fold" in name):
            yield name.replace(" ", "-"), [name]
    for label, pattern in [("pad-mini", "iPad mini"), ("pad-large", "iPad Pro 13")]:
        yield label, list(reversed([name for name in types if name.startswith(pattern)]))


def capture(udid, bundle, label, watch):
    modes = ["ru", "en-large"]
    if label in ("SE", "mini", "max", "pro"):
        modes.append("landscape")
    measurements = []
    for mode in modes:
        args = ["-AppleLanguages", "(ru)", "-AppleLocale", "ru_RU"]
        if mode != "ru":
            sim("terminate", udid, bundle)
        if mode == "landscape":
            args.append("-sproutLandscapeAward")
        if mode == "en-large":
            if not watch:
                sim("ui", udid, "appearance", "dark")
            args = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                    "-toured", "YES", "-UIPreferredContentSizeCategoryName",
                    "UICTContentSizeCategoryAccessibilityXXXL"]
        if not watch:
            data = Path(sim("get_app_container", udid, bundle, "data"))
            measure = data / "Documents/size.txt"
            measure.unlink(missing_ok=True)
        result = sim("launch", udid, bundle, *args)
        pid = int(result.split(":")[-1].strip())
        if mode == "landscape":
            time.sleep(3)
            sim("io", udid, "screenshot", str(OUT / f"{label}-start.png"))
            time.sleep(6)
        else:
            time.sleep(8)
        os.kill(pid, 0)
        dest = OUT / f"{label}-{mode}.png"
        sim("io", udid, "screenshot", str(dest))
        os.kill(pid, 0)
        if dest.stat().st_size < 1024:
            raise RuntimeError(f"Empty screenshot {dest}")
        if not watch:
            if not measure.exists():
                raise RuntimeError(f"{mode}: no geometry from running app")
            info = measure.read_text()
            measurements.append(info)
            width, height = map(int, info.split()[0].split("x"))
            if min(width, height) <= 0 or (mode == "landscape" and width <= height):
                raise RuntimeError(f"{mode}: unexpected window size {info}")
    return measurements


GROUPS = {
    "compact": {"SE", "mini", "XR"},
    "regular": {"regular", "island", "pro"},
    "wide": {"air", "plus", "max"},
    "tablet": {"pad-mini", "pad-large"},
    "watch-small": {"watch40", "watch41", "watch42"},
    "watch-large": {"watch44", "watch45", "watch46", "watch49"},
}


def main(group):
    targets = GROUPS[group]
    OUT.mkdir(exist_ok=True)
    records, failures = [], []
    for watch, app in [(False, APP), (True, WATCH)]:
        if watch != group.startswith("watch"):
            continue
        platform = "watchOS" if watch else "iOS"
        rt, types = runtime(platform)
        bundle = plistlib.loads((app / "Info.plist").read_bytes())["CFBundleIdentifier"]
        print(f"::notice::{rt} {bundle}", flush=True)
        if group == "wide":
            print("::notice::SDK phones: " + ", ".join(t for t in types if t.startswith("iPhone")))
        for label, choices in select(types, watch):
            if label not in targets and not (group == "wide" and label.startswith("iPhone-")):
                continue
            name = next((name for name in choices if name in types), None)
            if not name:
                print(f"::warning::No compatible simulator for {label}", flush=True)
                records.append([label, rt, None, "unavailable"])
                continue
            udid = None
            try:
                udid = sim("create", "Sprout-" + label, types[name], rt)
                sim("bootstatus", udid, "-b", timeout=195)
                sim("install", udid, str(app))
                sizes = capture(udid, bundle, label, watch)
                (OUT / f"{label}.txt").write_text(name + ": " + ", ".join(sizes))
                print(f"{label} {name} captured {sizes}", flush=True)
                records.append([label, rt, name, "captured"])
            except (RuntimeError, ValueError, OSError, subprocess.TimeoutExpired) as exc:
                why = str(exc).replace("\n", " ")
                print(f"::error::{label} {name} — {why}", flush=True)
                records.append([label, rt, name, why])
                failures.append(label)
            finally:
                if udid:
                    for command in ["shutdown", "delete"]:
                        try:
                            sim(command, udid)
                        except (RuntimeError, subprocess.TimeoutExpired) as error:
                            print(f"::warning::{command} {label}: {error}")
                (OUT / "devices.json").write_text(json.dumps(records, indent=2))
    summaries = [p.read_text() for p in sorted(OUT.glob("*.txt"))]
    for i in range(0, len(summaries), 4):
        print("::notice::" + " / ".join(summaries[i:i+4]))
    if not any(status == "captured" for _, _, _, status in records):
        failures.append(group)
    if failures:
        raise SystemExit("Unverified devices: " + ", ".join(failures))


if __name__ == "__main__":
    main(sys.argv[1])
