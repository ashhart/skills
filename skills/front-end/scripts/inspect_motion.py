#!/usr/bin/env python3
"""Extract a time-ordered contact sheet from a short interval in a local screen recording."""
import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile


def run(command):
    subprocess.run(command, check=True, timeout=45)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("movie", type=Path, help="Local .mov, .mp4 or .m4v recording")
    parser.add_argument("sheet", type=Path, help="New PNG file")
    parser.add_argument("--start", type=float, required=True, help="First sample in seconds")
    parser.add_argument("--end", type=float, required=True, help="Last sample in seconds")
    parser.add_argument("--frames", type=int, default=6, choices=(3, 6, 9, 12))
    parser.add_argument("--width", type=int, default=360, help="Width of each frame in pixels")
    args = parser.parse_args()
    if not shutil.which("ffmpeg"):
        parser.error("Install ffmpeg or inspect the recording in a local video viewer.")
    movie = args.movie.resolve()
    if not movie.is_file() or movie.suffix.lower() not in {".mov", ".m4v", ".mp4"}:
        parser.error("Select a local MOV or MP4 recording.")
    if args.sheet.suffix.lower() != ".png" or args.sheet.exists():
        parser.error("Choose a new .png output path.")
    if not (0 <= args.start < args.end and args.end - args.start <= 30):
        parser.error("Select an increasing interval of at most 30 seconds.")
    if not 100 <= args.width <= 960:
        parser.error("Use a frame width from 100 to 960 pixels.")
    marks = [args.start + (args.end - args.start) * n / (args.frames - 1) for n in range(args.frames)]
    base = ["ffmpeg", "-nostdin", "-loglevel", "error", "-protocol_whitelist", "file"]
    with tempfile.TemporaryDirectory(prefix="motion-review-") as tmp:
        directory = Path(tmp)
        for n, t in enumerate(marks):
            frame = directory / f"{n:02}.png"
            run(base + ["-ss", f"{t:.6f}", "-f", "mov", "-i", str(movie), "-map", "0:v:0",
                        "-frames:v", "1", "-vf", f"scale={args.width}:-2:flags=lanczos,setsar=1",
                        "-map_metadata", "-1", str(frame)])
            if not frame.exists() or frame.stat().st_size == 0:
                parser.error(f"No frame at {t:.3f}s. Move the interval inside the recording.")
        sheet = directory / "sheet.png"
        run(base + ["-i", str(directory / "%02d.png"), "-frames:v", "1",
                    "-vf", f"tile=3x{args.frames // 3}:padding=6:color=0x171923",
                    "-map_metadata", "-1", str(sheet)])
        args.sheet.parent.mkdir(parents=True, exist_ok=True)
        with sheet.open("rb") as source, args.sheet.open("xb") as target:
            shutil.copyfileobj(source, target)
        print("Read left to right, then down. Requested times in seconds")
        for i in range(0, len(marks), 3):
            print("  ".join(f"{v:7.3f}" for v in marks[i:i + 3]))
        print(args.sheet)


if __name__ == "__main__":
    main()
