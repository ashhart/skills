#!/usr/bin/env python3
"""Type-check the SwiftUI kit or capture its static layout fixture. For motion review use inspect_motion.py."""
import argparse
from pathlib import Path
import platform
import plistlib
import shutil
import subprocess
import tempfile
import time
import uuid

ASSETS = Path(__file__).resolve().parents[1] / "assets"
MAIN = """import SwiftUI
@main struct MaterialReview: App {
    var body: some Scene {
        WindowGroup {
            OrbitCollectionExample()
                .onAppear {
                    let folder = FileManager.default.temporaryDirectory
                    try? Data().write(to: folder.appendingPathComponent("visible"))
                }
        }
    }
}
"""


def run(*args, timeout=120, check=True):
    return subprocess.run(args, text=True, stdout=subprocess.PIPE, check=check,
                          timeout=timeout).stdout.strip()


def compile_example(folder, build):
    source = folder / "Entry.swift"
    source.write_text(MAIN)
    sdk = run("xcrun", "--sdk", "iphonesimulator", "--show-sdk-path")
    cmd = ["xcrun", "--sdk", "iphonesimulator", "swiftc", "-swift-version", "6", "-parse-as-library",
           "-target", platform.machine() + "-apple-ios18.0-simulator", "-sdk", sdk,
           ASSETS / "OrbitSurfaces.swift", ASSETS / "OrbitMotion.swift",
           ASSETS / "CollectionExample.swift", source]
    if not build:
        run(*cmd, "-typecheck")
        print("SwiftUI primitives and example type-checked.")
        return
    app = folder / "MaterialReview.app"
    app.mkdir()
    identifier = "example.orbit.review.p" + uuid.uuid4().hex
    plist = {
        "CFBundleIdentifier": identifier, "CFBundleExecutable": "MaterialReview",
        "CFBundleName": "MaterialReview", "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
        "MinimumOSVersion": "18.0", "UIDeviceFamily": [1, 2], "UILaunchScreen": {},
        "UIApplicationSceneManifest": {"UIApplicationSupportsMultipleScenes": False}
    }
    (app / "Info.plist").write_bytes(plistlib.dumps(plist))
    run(*cmd, "-O", "-o", app / "MaterialReview")
    run("codesign", "--sign", "-", app)
    return app, identifier


def capture(app, bundle, dest, kind, runtime, settle):
    name = "Orbit style check " + uuid.uuid4().hex[:8]
    device = str(uuid.UUID(run("xcrun", "simctl", "create", name, kind, runtime))).upper()

    def sim(verb, *args, **options):
        return run("xcrun", "simctl", verb, device, *args, **options)

    print("Created a disposable simulator", device, flush=True)
    try:
        sim("bootstatus", "-b", timeout=240)
        sim("install", app)
        # Let first-boot banners clear before capturing the title and toolbar.
        time.sleep(settle)
        data = Path(sim("get_app_container", bundle, "data"))
        if not data.is_absolute() or not data.is_dir():
            raise RuntimeError("The temporary application has no data container.")
        ready = data / "tmp" / "visible"
        for label, appearance, contrast, size in [
            ("light", "light", "disabled", "large"),
            ("dark", "dark", "disabled", "large"),
            ("contrast", "dark", "enabled", "large"),
            ("large-type", "light", "disabled", "accessibility-large")
        ]:
            sim("ui", "appearance", appearance)
            sim("ui", "increase_contrast", contrast)
            sim("ui", "content_size", size)
            ready.unlink(missing_ok=True)
            run("xcrun", "simctl", "launch", "--terminate-running-process", device, bundle)
            deadline = time.monotonic() + 15
            while not ready.exists() and time.monotonic() < deadline:
                time.sleep(0.2)
            if not ready.exists():
                raise RuntimeError(f"Sample did not appear for {label}.")
            time.sleep(1.2)
            target = dest / (label + ".png")
            sim("io", "screenshot", target)
            if not target.read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
                raise RuntimeError(f"Invalid screenshot for {label}.")
            print(target, flush=True)
    finally:
        try:
            sim("shutdown", timeout=45, check=False)
        finally:
            sim("delete", timeout=60)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--render", type=Path, help="New or empty folder for four PNG captures")
    parser.add_argument("--device-type", help="Installed single-display iPhone or iPad simulator type identifier")
    parser.add_argument("--runtime", help="Installed iOS simulator runtime identifier")
    parser.add_argument("--settle", type=int, default=15, help="Seconds to wait after setup for system banners to clear")
    options = parser.parse_args()
    if not 0 <= options.settle <= 90:
        parser.error("--settle accepts 0 through 90 seconds.")
    if not shutil.which("xcrun"):
        parser.error("This example requires Xcode and the iOS Simulator SDK.")
    if options.render:
        kind = options.device_type or ""
        if not kind.startswith(("com.apple.CoreSimulator.SimDeviceType.iPhone", "com.apple.CoreSimulator.SimDeviceType.iPad")) or "Duo" in kind:
            parser.error("Pick a single-display --device-type from xcrun simctl list devicetypes.")
        if not (options.runtime or "").startswith("com.apple.CoreSimulator.SimRuntime.iOS-"):
            parser.error("Pick --runtime from xcrun simctl list runtimes.")
        dest = options.render.resolve()
        dest.mkdir(parents=True, exist_ok=True)
        if any(dest.iterdir()):
            parser.error("Choose an empty output folder. Existing captures will not be overwritten.")
    elif options.device_type or options.runtime:
        parser.error("Specify --render as well as the device type and runtime.")
    with tempfile.TemporaryDirectory(prefix="orbit-style-") as temp:
        result = compile_example(Path(temp), options.render is not None)
        if result:
            capture(*result, dest, kind, options.runtime, options.settle)


if __name__ == "__main__":
    main()
