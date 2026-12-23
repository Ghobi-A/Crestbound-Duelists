"""Generate art candidates with PixelLab under a hard generation cap.

    python tools/pixellab.py balance
    python tools/pixellab.py run jobs.json --out DIR

`jobs.json` is a list of jobs:

    {"name": "greymaw_defeat_a", "endpoint": "animate-pixminimax",
     "images": {"first_frame": "tools/battle_sources/greymaw/idle_00.png"},
     "body": {"description": "...", "frame_count": 8, "seed": 11}, "cost": 1}

`images` are files sent as base64 under the named field. `cost` is the
expected price in generations. Results are written to DIR/<name>/NN.png and
every job is appended to the ledger (tools/art_candidates/ledger.jsonl), so
any picture in the game can be traced to its prompt, seed and job id. The id is
written as soon as the job is accepted: a run that is interrupted collects the
job next time instead of paying for it twice.

The cap is enforced before each submission from the account's own balance:
nothing is sent once BUDGET generations have gone since the ledger's first
entry, counting jobs still in flight. Finished jobs are skipped on a re-run.

Requests carry the prompts and pictures and nothing else: no project name, no
personal details, in the headers or the body.

Nothing here writes to game/. Candidates become game art only through the
build scripts, after somebody has looked at them.

The token comes from PIXELLAB_API_TOKEN. Where a proxy adds the credential
itself, leave the variable unset.
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import os
import re
import sys
import threading
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
API = "https://api.pixellab.ai/v2"
LEDGER = ROOT / "tools/art_candidates/ledger.jsonl"
BUDGET = 1700            # generations the owner approved: 1,000 for Chapter Two, then 700 more
WORKERS = 8
POLL_SECONDS = 6
JOB_TIMEOUT = 900

_lock = threading.Lock()
_in_flight = 0.0


def call(path: str, body: dict | None = None) -> dict:
    headers = {"Content-Type": "application/json", "User-Agent": "art-tools/1.0"}
    token = os.environ.get("PIXELLAB_API_TOKEN")
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(6):
        request = urllib.request.Request(f"{API}/{path}", data=data, headers=headers)
        try:
            with urllib.request.urlopen(request, timeout=120) as response:
                return json.loads(response.read())
        except urllib.error.HTTPError as error:
            detail = re.sub(r'"base64": ?"[^"]*"', '"base64": "..."', error.read().decode(errors="replace"))[:400]
            # Too many jobs at once, or the service hiccuped: wait and try again.
            if error.code in (429, 502, 503, 504) and attempt < 5:
                time.sleep(8 * (attempt + 1))
                continue
            raise RuntimeError(f"{path}: HTTP {error.code} {detail}") from error
        except urllib.error.URLError as error:
            # A lost POST may still have been accepted, so only reads repeat.
            if body is None and attempt < 5:
                time.sleep(4 * (attempt + 1))
                continue
            raise RuntimeError(f"{path}: {error}") from error
    raise RuntimeError(f"{path}: gave up")


def balance() -> float:
    return float(call("balance")["subscription"]["generations"])


def ledger() -> list[dict]:
    if not LEDGER.exists():
        return []
    return [json.loads(line) for line in LEDGER.read_text().splitlines() if line.strip()]


def record(entry: dict) -> None:
    LEDGER.parent.mkdir(parents=True, exist_ok=True)
    with _lock, LEDGER.open("a") as handle:
        handle.write(json.dumps(entry, sort_keys=True) + "\n")


def reserve(cost: float, opening: float) -> None:
    """Hold `cost` generations for a job, or refuse it."""
    global _in_flight
    with _lock:
        spent = opening - balance()
        if spent + _in_flight + cost > BUDGET:
            raise RuntimeError(f"cap: {spent:.1f} spent, {_in_flight:.1f} in flight, {cost} asked, budget {BUDGET}")
        _in_flight += cost


def release(cost: float) -> None:
    global _in_flight
    with _lock:
        _in_flight -= cost


def encode(path: Path) -> dict:
    return {"type": "base64", "base64": base64.b64encode(path.read_bytes()).decode(), "format": "png"}


def decode(image: dict) -> Image.Image:
    raw = image.get("base64", "")
    data = base64.b64decode(raw.split(",", 1)[-1])
    if image.get("type") == "rgba_bytes":
        return Image.frombytes("RGBA", (int(image["width"]), int(image["height"])), data)
    return Image.open(io.BytesIO(data)).convert("RGBA")


def pictures(result: object) -> list[Image.Image]:
    """Every image in a job's result, in the order the service lists them."""
    found: list[Image.Image] = []
    if isinstance(result, dict):
        if isinstance(result.get("base64"), str):
            return [decode(result)]
        for key in ("images", "image", "frames", "rotations"):
            if key in result:
                found += pictures(result[key])
                if found:
                    return found
    elif isinstance(result, list):
        for item in result:
            found += pictures(item)
    return found


def unfinished(name: str) -> str | None:
    """The id of a job this name was charged for but never collected."""
    last = next((e for e in reversed(ledger()) if e.get("name") == name), {})
    return last.get("job_id") if last.get("status") in ("submitted", "timeout") else None


def run_job(job: dict, out: Path, opening: float) -> str:
    name, cost = job["name"], float(job.get("cost", 1))
    folder = out / name
    if folder.exists() and any(folder.glob("*.png")):
        return f"{name}: already here"
    job_id = unfinished(name)
    body = dict(job.get("body", {}))
    for field, source in job.get("images", {}).items():
        body[field] = encode(Path(source) if Path(source).is_absolute() else ROOT / source)
    # Style references carry their size beside the picture.
    for field, source in job.get("sized_images", {}).items():
        path = Path(source) if Path(source).is_absolute() else ROOT / source
        with Image.open(path) as image:
            body[field] = {"image": encode(path), "size": {"width": image.width, "height": image.height}}
            if job.get("usage"):
                body[field]["usage_description"] = job["usage"]
    # Subject references: a list of [file, what to take from it].
    for source, use in job.get("references", []):
        path = Path(source) if Path(source).is_absolute() else ROOT / source
        with Image.open(path) as image:
            body.setdefault("reference_images", []).append(
                {"image": encode(path), "size": {"width": image.width, "height": image.height}, "usage_description": use})
    # Style references for generate-with-style-v2: the picture comes back at their size.
    for source in job.get("style_images", []):
        path = Path(source) if Path(source).is_absolute() else ROOT / source
        with Image.open(path) as image:
            body.setdefault("style_images", []).append({"image": encode(path), "width": image.width, "height": image.height})
    reserve(cost, opening)
    try:
        status, deadline = {}, time.time() + JOB_TIMEOUT
        if job_id is None:
            submitted = call(job["endpoint"], body)
            job_id = submitted.get("background_job_id") or submitted.get("job_id")
            if job_id is None:
                # The small endpoints (pixen, pixflux) answer with the picture itself.
                status = {"status": "completed", "usage": submitted.get("usage"), "last_response": submitted}
            else:
                record({"name": name, "job_id": job_id, "status": "submitted"})
        while job_id is not None and time.time() < deadline:
            time.sleep(POLL_SECONDS)
            status = call(f"background-jobs/{job_id}")
            if status.get("status") in ("completed", "failed"):
                break
        sources = {**job.get("images", {}), **job.get("sized_images", {}),
                   **{f"reference_{i}": source for i, (source, _use) in enumerate(job.get("references", []))},
                   **{f"style_{i}": source for i, source in enumerate(job.get("style_images", []))}}
        entry = {"name": name, "endpoint": job["endpoint"], "job_id": job_id, "status": status.get("status", "timeout"),
                 "usage": status.get("usage"), "images": {k: "/".join(Path(v).parts[-3:]) for k, v in sources.items()},
                 "body": job.get("body", {}), "at": time.strftime("%Y-%m-%d %H:%M", time.gmtime())}
        if entry["status"] != "completed":
            entry["detail"] = str((status.get("last_response") or {}))[:300]
            record(entry)
            return f"{name}: {entry['status']} {entry['detail']}"
        frames = pictures(status.get("last_response"))
        folder.mkdir(parents=True, exist_ok=True)
        for index, frame in enumerate(frames):
            frame.save(folder / f"{index:02}.png")
        entry["frames"] = len(frames)
        record(entry)
        return f"{name}: {len(frames)} pictures"
    finally:
        release(cost)


def run(jobs: list[dict], out: Path) -> int:
    entries = ledger()
    opening = next((e["opening_balance"] for e in entries if "opening_balance" in e), None)
    if opening is None:
        opening = balance()
        record({"opening_balance": opening, "budget": BUDGET, "at": time.strftime("%Y-%m-%d %H:%M", time.gmtime())})
    failures = 0

    def attempt(job: dict) -> str:
        nonlocal failures
        try:
            line = run_job(job, out, opening)
        except Exception as error:  # one bad job must not stop the others
            line = f"{job['name']}: ERROR {error}"
        if "ERROR" in line or "failed" in line or "timeout" in line:
            failures += 1
        print(line, flush=True)
        return line

    with ThreadPoolExecutor(WORKERS) as pool:
        list(pool.map(attempt, jobs))
    print(f"spent {opening - balance():.1f} of {BUDGET} generations; {failures} failed", flush=True)
    return failures


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("balance")
    runner = commands.add_parser("run")
    runner.add_argument("jobs", type=Path)
    runner.add_argument("--out", type=Path, required=True)
    options = parser.parse_args()
    if options.command == "balance":
        opening = next((e["opening_balance"] for e in ledger() if "opening_balance" in e), None)
        now = balance()
        print(f"{now:.1f} generations left" + ("" if opening is None else f"; {opening - now:.1f} of {BUDGET} spent"))
        return 0
    return 1 if run(json.loads(options.jobs.read_text()), options.out) else 0


if __name__ == "__main__":
    sys.exit(main())
