#!/usr/bin/env python3
"""Read a built iOS application and verify selected packaging expectations offline."""
import argparse
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys


def info(path):
    with (path / "Info.plist").open("rb") as stream:
        data = plistlib.load(stream)
    if not isinstance(data, dict):
        raise ValueError("Invalid Info.plist")
    return data


def signed(item):
    result = subprocess.run(["codesign", "--verify", "--strict", "--deep", item], capture_output=True)
    if result.returncode:
        raise ValueError("Signature verification failed")
    ent = subprocess.run(["codesign", "-d", "--entitlements", ":-", item], capture_output=True)
    if ent.returncode:
        raise ValueError("Could not read signed entitlements")
    return plistlib.loads(ent.stdout) if ent.stdout else {}


def audit(args):
    app = args.app.resolve()
    if not app.is_dir() or app.suffix != ".app":
        raise ValueError("Provide a built .app directory")
    if (args.signed or args.push or args.shared_keychain) and not shutil.which("codesign"):
        raise ValueError("Signature and entitlement checks require macOS codesign")
    main = info(app)
    build = main.get("CFBundleVersion")
    identifier = main.get("CFBundleIdentifier")
    if not build or not identifier:
        raise ValueError("Application metadata lacks a build number or identifier")
    problems = []
    components = [app] + sorted((app / "Watch").glob("*.app"))
    for parent in list(components):
        components.extend(sorted((parent / "PlugIns").glob("*.appex")))
    checked = set()
    groups = []
    expected = set()
    if args.widget or args.shared_keychain:
        expected.add("widget")
    if args.watch:
        expected.add("watch")
    if args.build and str(build) != args.build:
        problems.append("Unexpected build number")
    if args.platform:
        platform = main.get("CFBundleSupportedPlatforms", [])
        if args.platform not in platform:
            problems.append("Product platform does not match the requested destination")
    if args.universal and not {1, 2}.issubset(set(main.get("UIDeviceFamily", []))):
        problems.append("Expected both iPhone and iPad in UIDeviceFamily")
    for part in components:
        if not part.resolve().is_relative_to(app):
            problems.append("An embedded product points outside the app")
            continue
        data = info(part)
        extension = data.get("NSExtension", {}).get("NSExtensionPointIdentifier")
        if part == app:
            role = "app"
        elif part.parent == app / "Watch":
            role = "watch"
        elif extension == "com.apple.widgetkit-extension" and part.parent == app / "PlugIns":
            role = "widget"
        else:
            role = "extension"
        checked.add(role)
        name = data.get("CFBundleExecutable", "")
        executable = part / name
        if not name or Path(name).name != name or not executable.resolve().is_relative_to(part.resolve()) or not executable.is_file():
            problems.append(f"{role} has no valid executable")
            continue
        if not data.get("CFBundleIdentifier"):
            problems.append(f"Missing {role} identifier")
        if str(data.get("CFBundleVersion")) != str(build):
            problems.append(f"Mismatched {role} build number")
        if role == "watch" and args.watch:
            if 4 not in data.get("UIDeviceFamily", []) or data.get("WKCompanionAppBundleIdentifier") != identifier:
                problems.append("Watch target family or companion identifier mismatch")
        if args.forbid_marker:
            binary = executable.read_bytes()
            if any(marker.encode() in binary for marker in args.forbid_marker):
                problems.append(f"Unexpected test marker in {role}")
        if args.signed or args.push or args.shared_keychain:
            try:
                ent = signed(part)
            except ValueError as error:
                problems.append(f"{role} {error}")
                continue
            if role == "app" and args.push and ent.get("aps-environment") != args.push:
                problems.append("Push environment absent or mismatched on signed app")
            if args.shared_keychain and role in ("app", "widget"):
                access = ent.get("keychain-access-groups", [])
                primary = ent.get("application-identifier")
                if not access or not primary or access[0] != primary:
                    problems.append(f"Expected the private {role} group to remain primary")
                groups.append((primary, set(access)))
        print(f"{role} build {data.get('CFBundleVersion')} · families {data.get('UIDeviceFamily', [])}")
    for missing in sorted(expected - checked):
        problems.append(f"Missing {missing} product")
    if args.shared_keychain and len(groups) >= 2:
        common = set.intersection(*(values for _, values in groups))
        if not common or any(primary in common for primary, _ in groups):
            problems.append("App and widgets need a distinct shared Keychain group")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--build")
    parser.add_argument("--platform", choices=["iPhoneOS", "iPhoneSimulator"])
    parser.add_argument("--universal", action="store_true", help="Check iPhone and iPad family declarations")
    parser.add_argument("--watch", action="store_true", help="Require an embedded companion for this iOS app")
    parser.add_argument("--widget", action="store_true")
    parser.add_argument("--signed", action="store_true", help="Verify signatures with codesign")
    parser.add_argument("--push", choices=["development", "production"], help="Check the signed app's push environment")
    parser.add_argument("--shared-keychain", action="store_true", help="Check the Orbit-style private-first group arrangement")
    parser.add_argument("--forbid-marker", action="append", default=[], help="Reject an exact string in any product executable")
    try:
        problems = audit(parser.parse_args())
    except (OSError, ValueError, TypeError, AttributeError, plistlib.InvalidFileException) as error:
        print(f"Inspection did not complete. {error}", file=sys.stderr)
        return 2
    for problem in problems:
        print(f"FAIL · {problem}", file=sys.stderr)
    if problems:
        return 1
    print("Requested packaging checks passed. Launch and service operation still need separate evidence.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
