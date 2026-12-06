#!/usr/bin/env python3
"""Write data/watch.json, a small file for the Apple Watch app and its complications.

data/playlists.json is over 2 MB, too much for a watch to download, so this keeps
only what the watch shows: today's daf, the current masechta and the newest shiurim.
Runs after scripts/sync_playlists.py. Uses only the Python standard library.
"""
import json
from pathlib import Path

DATA = Path(__file__).resolve().parent.parent / "data"
LATEST = 40


def when(track):
    return track.get("uploaded") or track.get("date") or ""


def shiur(track, playlist):
    return {
        "id": track["id"],
        "title": track["title"],
        "playlist": playlist.get("short") or playlist["title"],
        "uploaded": when(track),
        "duration": track.get("duration"),
        "audio": track["audio"],
        "artwork": track.get("artwork") or playlist.get("artwork"),
    }


def main():
    src = json.loads((DATA / "playlists.json").read_text())
    playlists = [p for p in src["playlists"] if any(t.get("audio") for t in p["tracks"])]

    seen, everything = set(), []
    for p in playlists:
        for t in p["tracks"]:
            if t.get("audio") and t["id"] not in seen:
                seen.add(t["id"])
                everything.append(shiur(t, p))
    everything.sort(key=lambda s: s["uploaded"], reverse=True)

    # The same choice as the phone's Daf tab: the first daf playlist, newest shiur.
    daf = next((p for p in playlists if p.get("category") == "daf"), None)
    masechta, today = None, None
    if daf:
        tracks = sorted((t for t in daf["tracks"] if t.get("audio")), key=when, reverse=True)
        masechta = {
            "title": daf.get("short") or daf["title"],
            "artwork": daf.get("artwork"),
            "shiurim": [shiur(t, daf) for t in tracks[:LATEST]],
        }
        today = masechta["shiurim"][0] if masechta["shiurim"] else None

    out = {"updated": src.get("updated"), "today": today, "masechta": masechta, "latest": everything[:LATEST]}
    (DATA / "watch.json").write_text(json.dumps(out, ensure_ascii=False, indent=1) + "\n")
    print(f"Wrote data/watch.json: {len(out['latest'])} shiurim, today {today['title'] if today else 'none'}")


if __name__ == "__main__":
    main()
