"""Reads the public AUSNUT 2023 files (© Food Standards Australia New Zealand) and prints them, packed, to the log.
Runs on a GitHub runner ([food-ausnut]); tools/ausnut-build.mjs makes the app's list from what it prints."""
import base64, csv, gzip, io, re, urllib.parse, urllib.request
import openpyxl
PAGE = "https://www.foodstandards.gov.au/science-data/food-nutrient-databases/ausnut/data-files"
def get(u):
    r = urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0"})
    return urllib.request.urlopen(r, timeout=90).read()
links = [urllib.parse.urljoin(PAGE, h) for h in re.findall(r'href="([^"]+\.xlsx[^"]*)"', get(PAGE).decode("utf8", "replace"))]
for l in links: print("LINK", l)
want = {"details": "food details", "profiles": "food nutrient profiles", "measures": "food measures"}
for key, name in want.items():
    u = next(l for l in links if name in urllib.parse.unquote(l).lower().replace("-", " ") and "supplement" not in l.lower())
    wb = openpyxl.load_workbook(io.BytesIO(get(u)), read_only=True, data_only=True)
    for ws in wb.worksheets:
        out = io.StringIO(); w = csv.writer(out); n = 0
        for row in ws.iter_rows(values_only=True):
            if any(c is not None for c in row): w.writerow(["" if c is None else c for c in row]); n += 1
        print(f"SHEET {key}|{ws.title}|{n} rows")
        if n < 100: print(out.getvalue()[:3000]); continue
        b = base64.b64encode(gzip.compress(out.getvalue().encode(), 9)).decode()
        print(f"BEGIN {key}")
        for i in range(0, len(b), 4000): print(b[i:i + 4000])
        print(f"END {key}")
