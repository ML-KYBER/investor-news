#!/usr/bin/env python3
import json
import os
import shutil
import signal
import subprocess
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

from PIL import Image

root = Path(__file__).resolve().parent.parent
os.chdir(root)

sim = os.environ.get("SIM")
build = os.environ.get("BUILD_DIR", "/tmp/investor-news-build")
work = Path(os.environ.get("FILMS_WORK", "/tmp/investor-news-films"))
ffmpeg = os.environ.get("FFMPEG", "ffmpeg")
bundle = "io.github.ml-kyber.investornews"
project = ["-project", "Investor news.xcodeproj", "-scheme", "Tours"]
films_dir = root / "docs/films"
images = root / "docs/images"

films = {
    "first-run": ("testFirstRun", "The welcome pages and the four tabs", "settings", "-welcomePage 0", 2),
    "radar-briefing": ("testRadar", "The morning briefing and what is new since last time", "radar", "-open briefing", 2),
    "why-a-stock-moves": ("testWhy", "A company page and why the stock is moving", "company", "-open company/Vestas-Wind-Systems", 5),
    "market": ("testMarket", "The market: pulse, board and compare", "market", "-tab markets", 2),
    "live-and-events": ("testLive", "A sample channel, then an event with countdown and sign-up", "hca", "-open channel/1", 3),
    "news-stories": ("testNews", "The news tab and one story from several outlets", "news", "-tab news", 2),
    "valuation": ("testValuation", "A valuation of the invented company", "company", "-open valuation", 2),
    "recording-and-transcript": ("testRecording", "A sample recording and its transcript", "hca", "-open event/sample-recording", 2),
    "settings": ("testSettings", "The demo switch, dark mode and Danish", "settings", "-settings", 2),
}

loops = {
    "news": ("news-stories", 1.0, 9.0),
    "hca": ("recording-and-transcript", 1.0, 9.0),
    "market": ("market", 1.0, 9.0),
    "radar": ("radar-briefing", 1.0, 9.0),
}


def run(*command, **options):
    return subprocess.run(command, check=True, **options)


def simctl(*arguments, check=True):
    return subprocess.run(["xcrun", "simctl", *arguments], check=check, capture_output=True, text=True).stdout


def record(names):
    global sim
    if not sim:
        devices = json.loads(simctl("list", "devices", "available", "-j"))["devices"]
        sim = next(device["udid"] for group in devices.values() for device in group if device["name"] == "iPhone 18 Pro")
    simctl("boot", sim, check=False)
    simctl("bootstatus", sim)
    morning = datetime.now().replace(hour=9, minute=41).astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:00.000Z")
    simctl("status_bar", sim, "override", "--time", morning, "--batteryState", "charged", "--batteryLevel", "100", "--dataNetwork", "wifi", "--wifiMode", "active", "--wifiBars", "3", "--cellularMode", "active", "--cellularBars", "4", "--operatorName", "")
    destination = ["-destination", f"platform=iOS Simulator,id={sim}", "-derivedDataPath", build, "-quiet"]
    run("xcodebuild", "build-for-testing", *project, "-configuration", "Debug", *destination)
    simctl("uninstall", sim, bundle, check=False)
    simctl("install", sim, f"{build}/Build/Products/Debug-iphonesimulator/Investor news.app")
    run("python3", "scripts/seed.py", sim, bundle)
    container = simctl("get_app_container", sim, bundle, "data").strip()
    settings = f"{container}/Library/Preferences/{bundle}"
    for key, value in {
        "language": "en",
        "appearance": "light",
        "registration.FNAME": "Alex",
        "registration.LNAME": "Sample",
        "registration.EMAIL": "alex.sample@example.com",
    }.items():
        simctl("spawn", sim, "defaults", "write", settings, key, "-string", value)

    signals = work / "signals"
    shutil.rmtree(signals, ignore_errors=True)
    signals.mkdir(parents=True)
    only = [f"-only-testing:Tours/FilmTour/{films[name][0]}" for name in names]
    tests = subprocess.Popen(
        ["xcodebuild", "test-without-building", *project, *destination, *only],
        env={**os.environ, "TEST_RUNNER_FILMS_DIR": str(signals)},
    )
    recorder, current, started = None, None, 0.0
    try:
        while tests.poll() is None:
            if recorder is None:
                waiting = [path for path in signals.glob("*.ready") if not path.with_suffix(".go").exists()]
                if waiting:
                    current = waiting[0].with_suffix("")
                    movie = work / f"{waiting[0].stem}.mov"
                    recorder = subprocess.Popen(["xcrun", "simctl", "io", sim, "recordVideo", "--codec", "h264", "--force", str(movie)], stderr=subprocess.PIPE, text=True)
                    while "Recording started" not in (line := recorder.stderr.readline()):
                        if not line:
                            raise RuntimeError("The recorder did not start")
                    started = time.monotonic()
                    Path(f"{current}.go").touch()
            elif Path(f"{current}.done").exists():
                length = time.monotonic() - started
                recorder.send_signal(signal.SIGINT)
                recorder.wait()
                recorder = None
                (work / f"{current.name}.seconds").write_text(str(length))
                Path(f"{current}.stopped").touch()
            time.sleep(0.1)
    finally:
        if recorder:
            recorder.send_signal(signal.SIGINT)
            recorder.wait()
        simctl("status_bar", sim, "clear")
    if tests.returncode:
        print("Some films reported a problem, see above")


def still_runs(source, seconds):
    width, height = 100, 218
    raw = run(ffmpeg, "-v", "error", "-i", str(source), "-vf", f"fps=30,tpad=stop_mode=clone:stop_duration=60,scale={width}:{height},format=gray", "-t", str(seconds), "-f", "rawvideo", "-", capture_output=True).stdout
    size = width * height
    frames = [raw[start:start + size] for start in range(0, len(raw) - size + 1, size)]
    cuts, anchor = [], 0
    for number in range(1, len(frames) + 1):
        moved = number == len(frames) or sum(1 for a, b in zip(frames[number][2 * width * 5:], frames[anchor][2 * width * 5:]) if abs(a - b) > 12) > 25
        if moved:
            if number - anchor > 66:
                cuts.append((anchor + 60, number - 1))
            anchor = number
    return cuts


def encode(name):
    takes = sorted(work.glob(f"{name}.*.mov"))
    if not takes:
        return False
    parts = []
    for take in takes:
        seconds = float(take.with_suffix(".seconds").read_text())
        cuts = still_runs(take, seconds)
        chain = f"fps=30,tpad=stop_mode=clone:stop_duration=60,trim=duration={seconds}"
        if cuts:
            chain += ",select='not(" + "+".join(f"between(n,{first},{last})" for first, last in cuts) + ")'"
        chain += ",setpts=N/30/TB,scale=590:-2:flags=lanczos,format=yuv420p"
        part = take.with_suffix(".part.mp4")
        run(ffmpeg, "-v", "error", "-y", "-i", str(take), "-vf", chain, "-r", "30", "-an", "-c:v", "libx264", "-crf", "10", "-preset", "fast", str(part))
        parts.append(part)
    listing = work / f"{name}.txt"
    listing.write_text("".join(f"file '{part}'\n" for part in parts))
    films_dir.mkdir(parents=True, exist_ok=True)
    target = films_dir / f"{name}.mp4"
    run(ffmpeg, "-v", "error", "-y", "-f", "concat", "-safe", "0", "-i", str(listing), "-an", "-c:v", "libx264", "-crf", "24", "-preset", "slow", "-pix_fmt", "yuv420p", "-r", "30", "-movflags", "+faststart", "-map_metadata", "-1", str(target))
    still = work / f"{name}.png"
    run(ffmpeg, "-v", "error", "-y", "-ss", str(films[name][4]), "-i", str(target), "-frames:v", "1", str(still))
    Image.open(still).convert("RGB").save(films_dir / f"{name}.webp", "WEBP", quality=82, method=6)
    return True


def loop(name):
    film, start, length = loops[name]
    source = films_dir / f"{film}.mp4"
    raw = run(ffmpeg, "-v", "error", "-ss", str(start), "-t", str(length), "-i", str(source), "-vf", "fps=12,scale=360:782:flags=lanczos", "-pix_fmt", "rgb24", "-f", "rawvideo", "-", capture_output=True).stdout
    size = 360 * 782 * 3
    frames = [Image.frombytes("RGB", (360, 782), raw[at:at + size]) for at in range(0, len(raw) - size + 1, size)]
    target = images / "loops" / f"{name}.webp"
    target.parent.mkdir(parents=True, exist_ok=True)
    for quality in (75, 62, 50, 40, 30):
        frames[0].save(target, "WEBP", save_all=True, append_images=frames[1:], duration=83, loop=0, quality=quality, method=4)
        if target.stat().st_size <= 3_000_000:
            break


def write_index():
    index_file = images / "index.json"
    index = {entry["file"]: entry for entry in json.loads(index_file.read_text())}
    shared = {"language": "en", "appearance": "light", "textSize": "standard"}
    for name, (_, title, area, route, _) in films.items():
        if (films_dir / f"{name}.mp4").exists():
            file = f"../films/{name}.mp4"
            index[file] = {"file": file, "title": title, "area": area, **shared, "route": route, "kind": "film", "poster": f"../films/{name}.webp"}
    for name, (film, _, _) in loops.items():
        if (images / "loops" / f"{name}.webp").exists():
            _, title, area, route, _ = films[film]
            file = f"loops/{name}.webp"
            index[file] = {"file": file, "title": title, "area": area, **shared, "route": route, "kind": "loop"}
    kept = [index[name] for name in sorted(index) if (images / name).exists()]
    index_file.write_text(json.dumps(kept, indent=2, ensure_ascii=False) + "\n")


arguments = sys.argv[1:]
encode_only = "--encode" in arguments
names = [argument for argument in arguments if argument != "--encode"] or list(films)
work.mkdir(parents=True, exist_ok=True)
if not encode_only:
    for name in names:
        for old in work.glob(f"{name}.*"):
            old.unlink()
    record(names)
for name in names:
    if encode(name):
        print(name, (films_dir / f"{name}.mp4").stat().st_size // 1000, "kB")
for name, (film, _, _) in loops.items():
    if film in names and (films_dir / f"{film}.mp4").exists():
        loop(name)
        print("loop", name, (images / "loops" / f"{name}.webp").stat().st_size // 1000, "kB")
write_index()
