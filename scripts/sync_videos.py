#!/usr/bin/env python3
"""Add new shiur videos from the Hashevaynu YouTube channel to data/videos.json.

Runs with the SoundCloud sync (.github/workflows/sync-playlists.yml). Reads the
channel's public feed, which needs no key but only lists the newest 15 uploads,
so earlier ones are kept in the file.

Each shiur is on YouTube twice: an audio copy with just the logo, and the real
video, whose title ends in ": Video" or "(Video)". Only the real ones are kept.
Same rule as VideoStore.shiurTitle in the app.
"""
import json
import re
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "data" / "videos.json"
VIDEO = re.compile(r"[\s:(\[\-–—]+video[)\]\s.]*$", re.IGNORECASE)
NS = {"a": "http://www.w3.org/2005/Atom", "yt": "http://www.youtube.com/xml/schemas/2015"}


def parse(xml):
    """(id, title) of each real video in the feed, newest first."""
    for entry in ET.fromstring(xml).findall("a:entry", NS):
        vid = entry.findtext("yt:videoId", "", NS)
        title = entry.findtext("a:title", "", NS).strip()
        if vid and VIDEO.search(title):
            yield vid, title


def merge(old, found):
    found = [{"id": i, "title": t} for i, t in found]
    new_ids = {v["id"] for v in found}
    return found + [v for v in old if v["id"] not in new_ids]


def main():
    data = json.loads(OUT.read_text(encoding="utf-8"))
    url = f"https://www.youtube.com/feeds/videos.xml?channel_id={data['channel']}"
    try:
        with urllib.request.urlopen(url, timeout=30) as resp:
            found = list(parse(resp.read()))
    except Exception as e:  # YouTube being down must not stop the SoundCloud sync
        print(f"::warning::Could not read the YouTube feed: {e}")
        return
    videos = merge(data["videos"], found)
    if videos == data["videos"]:
        print("No new videos.")
        return
    data["videos"] = videos
    rows = ",\n".join("    " + json.dumps(v, ensure_ascii=False) for v in videos)
    OUT.write_text(f'{{\n  "channel": {json.dumps(data["channel"])},\n  "videos": [\n{rows}\n  ]\n}}\n', encoding="utf-8")
    print(f"{len(videos)} videos.")


if __name__ == "__main__":
    main()
