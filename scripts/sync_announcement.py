"""Read the announcement on hashevaynu.org/push and save it as data/announcement.json.

Edit that Squarespace page to change the announcement: one image, a heading, and a
line or two of text with the date. An optional button, or a line that is just a
link (like "Donate"), becomes the call to action; a link to the site's /donate
page opens the app's own Donate screen.
The app hides the announcement the day after its date. A line starting with
"Expires:" (or "Exp:") sets that date explicitly; otherwise the first date in the
text is used. An empty page means no announcement.
"""
import hashlib
import html
import json
import re
import sys
import urllib.parse
import urllib.request
from datetime import date, datetime, timezone
from pathlib import Path
from zoneinfo import ZoneInfo

PAGE = "https://www.hashevaynu.org/push"
OUT = Path(__file__).resolve().parent.parent / "data" / "announcement.json"
TZ = ZoneInfo("America/New_York")
MONTHS = {m: i for i, m in enumerate(
    ["january", "february", "march", "april", "may", "june", "july", "august",
     "september", "october", "november", "december"], 1)}
MONTHS.update({k[:3]: v for k, v in list(MONTHS.items())})
MONTHS["sept"] = 9


def fetch():
    req = urllib.request.Request(PAGE + "?format=json", headers={"User-Agent": "hashevaynu-app-sync"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def text_of(fragment):
    fragment = re.sub(r"<br\s*/?>", "\n", fragment)
    return html.unescape(re.sub(r"<[^>]+>", "", fragment)).strip()


def find_date(text, today):
    """First "Month Day[, Year]" in the text (day names and 1st/2nd/3rd are fine)."""
    pat = r"\b(" + "|".join(sorted(MONTHS, key=len, reverse=True)) + r")\.?\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?"
    m = re.search(pat, text, re.I)
    if not m:
        return None
    month, day = MONTHS[m.group(1).lower()], int(m.group(2))
    year = int(m.group(3)) if m.group(3) else today.year
    try:
        d = date(year, month, day)
    except ValueError:
        return None
    # No year given and the date is long past: it means next year (e.g. a January event posted in December).
    if not m.group(3) and (today - d).days > 180:
        d = date(year + 1, month, day)
    return d


def parse(page, today):
    main = page.get("mainContent") or ""
    image = next(iter(re.findall(r'data-src="(https://images\.squarespace-cdn\.com/[^"]+)"', main)), None)
    dims = re.search(r'data-image-dimensions="(\d+)x(\d+)"', main)
    title_m = re.search(r"<h[1-4][^>]*>(.*?)</h[1-4]>", main, re.S)
    title = text_of(title_m.group(1)) if title_m else ""
    raw_paras = re.findall(r"<p[^>]*>(.*?)</p>", main, re.S)

    # Call to action: a button block, or a paragraph that is only a link (like "Donate").
    cta = None
    btn = re.search(r'<a[^>]+href="([^"]+)"[^>]*class="[^"]*sqs-block-button-element[^"]*"[^>]*>(.*?)</a>', main, re.S) \
        or re.search(r'<a[^>]+class="[^"]*sqs-block-button-element[^"]*"[^>]+href="([^"]+)"[^>]*>(.*?)</a>', main, re.S)
    if btn:
        cta = (btn.group(1), text_of(btn.group(2)))
    paras = []
    for p in raw_paras:
        only_link = re.fullmatch(r'\s*(?:<[^a/][^>]*>\s*)*<a[^>]+href="([^"]+)"[^>]*>(.*?)</a>(?:\s*</?[^a][^>]*>)*\s*', p, re.S)
        if only_link and not cta:
            cta = (only_link.group(1), text_of(only_link.group(2)))
            continue
        if only_link:
            continue
        t = text_of(p)
        if t:
            paras.append(t)
    link = label = action = None
    if cta:
        link, label = html.unescape(cta[0]), cta[1] or "Learn more"
        if link.startswith("/"):
            link = "https://www.hashevaynu.org" + link
        # The site's own donate page opens the app's Donate screen instead.
        path = urllib.parse.urlsplit(link)
        action = "donate" if path.netloc.endswith("hashevaynu.org") and path.path.rstrip("/") == "/donate" else "url"

    exp_line = next((p for p in paras if re.match(r"\s*exp(ires)?\s*:", p, re.I)), None)
    body_lines = [p for p in paras if p is not exp_line]
    body = "\n".join(body_lines)
    when = find_date(exp_line, today) if exp_line else None
    when = when or find_date(title + "\n" + body, today)

    if not (title or body or image):
        return None
    ident = hashlib.sha1(f"{title}|{body}|{image}".encode()).hexdigest()[:12]
    return {
        "id": ident,
        "title": title,
        "body": body,
        "image": image,
        "imageAspect": round(int(dims.group(1)) / int(dims.group(2)), 3) if dims else None,
        "link": link,
        # cta.action is "donate" (open the app's Donate page) or "url" (open the link).
        "cta": {"label": label, "url": link, "action": action} if link else None,
        "date": when.isoformat() if when else None,
        # Shown through the end of its date (New York time), gone the day after.
        "showUntil": when.isoformat() if when else None,
    }


def main():
    today = datetime.now(TZ).date()
    try:
        page = fetch()
    except Exception as e:  # keep the last good copy if the site is down
        print(f"Could not read {PAGE}: {e}", file=sys.stderr)
        return
    item = parse(page, today)
    if item and item["showUntil"] and item["showUntil"] < today.isoformat():
        item = None  # already over
    out = {"announcements": [item] if item else [], "source": PAGE}
    old = json.loads(OUT.read_text()) if OUT.exists() else {}
    if {k: v for k, v in old.items() if k != "updated"} == out:
        print("No change.")
        return
    out["updated"] = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    OUT.write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(out, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
