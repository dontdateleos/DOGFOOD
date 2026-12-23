"""tools/food/ausnut.json, the Australian foods in Fuel's list, from AUSNUT 2023 (© Food Standards Australia New
Zealand). ausnut/raw.jsonl is the survey's names, group, figures per 100 g and serves, as published; names.txt is our
names for what people log most. The rest have their names shortened by the rules here. No figure is changed.
    python3 tools/ausnut-build.py"""
import collections, json, pathlib, re
here = pathlib.Path(__file__).parent / "food" / "ausnut"
SKIP = re.compile(r"^Infant|^Toddler|breast milk|medical foods|Fibre supplements|raising agents|Gelatine|^Yeast$|Essences|^Salt$|Herbs \(dried\)|Dry soup mix|Unspecified fats|Reptiles|Insects|Feathered game|Other mammalian game|Domestic water|Dry gravy|Unfortified dry|Fortified dry|Other additives", re.I)
DROP = re.compile(r"separable fat|crackling, raw|for use (?:in|on)|for homemade|for coating|^Coating, |not further defined.*not further")
RULES = [(r"baked, roasted, fried, (?:stir-fried, )?grilled(?:,)? (?:or )?BBQ'd(?: or deep fried)?", "fried, grilled or baked"),
         (r"boiled, casseroled, microwaved, poached, steamed or stewed", "poached or stewed"), (r"boiled, microwaved or steamed, drained", "boiled or steamed"),
         (r"boiled, microwaved, steamed or poached", "steamed or poached"), (r", commercial\b", ""), (r", not further defined", ""), (r" \(soy bean curd\)", ""), (r", as purchased", ""),
         (r"^Yoghurt, natural", "Yoghurt, plain"), (r", unfortified", ""), (r"added vitamins? .*$", "fortified"), (r"no fat removed", "with fat"), (r", peeled(?=,|$)", ""), (r"purchased frozen", "frozen"),
         (r"intense sweetened or diet", "no sugar"), (r"intense sweetened", "no sugar"), (r"beverage", "milk"), (r"^Coffee, flat white/cappuccino/latte, ", "Flat white, latte or cappuccino, "),
         (r"dairy milk alternative", "plant milk"), (r"fast food chain", "fast food"), (r"takeaway outlet", "takeaway"), (r"fetta \(feta\)", "feta"), (r"haloumi \(halloumi\)", "haloumi"),
         (r", in total weight.*", ""), (r"\s+,", ","), (r",\s*,", ","), (r"\s{2,}", " "), (r"[,\s]+$", "")]
def tidy(n):
    for a, b in RULES: n = re.sub(a, b, n)
    return n[:1].upper() + n[1:]
ours = {}
for l in (here / "names.txt").read_text().splitlines():
    if not l.strip() or l.startswith("#"): continue
    i, n, also, sv = l.split("|")
    ours[i] = (n, also, [(s.rsplit("=", 1)[0].strip(), float(s.rsplit("=", 1)[1])) for s in re.split(r",\s+(?=[^=]*=)(?!\d+ mL)", sv) if s.strip()])
FIRST = {"medium": 0, "regular": 0, "regular/large": 1, "": 0, "small": 2, "large": 1, "thick": 2}
MEAT = re.compile(r"beef|veal|lamb|mutton|pork|chicken|poultry|fish|crustacea|mollusc|meat|kangaroo|offal|liver|kidney|sausages|ham|bacon", re.I)
SOLID = re.compile(r"^cakes|slices|bread|pastry|biscuit|scone|muffin|pancake|confectionery|chocolate|bars|doughnut", re.I)
PLAIN = {"original", "green", "black", "blacks", "white", "large", "small", "single", "golden", "juice", "dairy", "country", "loaf", "circle", "daily", "mini", "light", "lite", "classic", "family", "with", "natural", "pack", "other", "homebrand", "brand"}
ALSO = {"yoghurt": "yogurt", "prawn": "shrimp", "capsicum": "bell pepper", "onion, spring": "scallion", "mince": "ground", "biscuit, sweet": "cookie", "zucchini": "courgette", "coriander": "cilantro", "eggplant": "aubergine", "rocket": "arugula", "porridge": "oatmeal"}
def serves(ms, group):
    out, seen, brands = [], set(), set()
    dens = next((g for q, a, b, c, d, g in ms if a.strip() == "density"), None)
    for q, a, b, c, d, g in ms:
        for w in re.findall(r"[A-Z][A-Za-z']{3,}", d):
            if w.lower() not in PLAIN: brands.add(w)
        if a.strip() in ("density", "millilitres") or not g or (a.strip() in ("cob", "turkish bread", "cupcake") and "read" in group): continue
        how = ", ".join(x for x in (b, c) if x and x != "regular")
        out.append((FIRST.get(b, 1), len(out), f"{q} {a}" + (f", {how}" if how else ""), round(g, 1)))
    out.sort(); keep = []
    if any(x[3] >= 8 for x in out): out = [x for x in out if x[3] >= 3]   # not a single pea or berry when there is a real serve
    for _, _, n, g in out:
        if n in seen or any(abs(g - k[1]) < 0.5 for k in keep): continue
        seen.add(n); keep.append((n, g))
        if len(keep) == 5: break
    if not keep and MEAT.search(group) and "dishes" not in group.lower(): keep = [("1 serve", 120)]
    elif not keep and dens and not SOLID.search(group): keep = [("1 cup", round(dens * 250)), ("1 tablespoon", round(dens * 20))]
    return keep, brands
foods, names, left = [], collections.Counter(), 0
for l in (here / "raw.jsonl").read_text().splitlines():
    i, name, group, kj, p, c, f, fib, alc, ms = json.loads(l)
    if (SKIP.search(group) or DROP.search(name)) and i not in ours: left += 1; continue
    # The parts must make the energy (17 kJ a gram of protein and carbs, 37 fat, 8 fibre, 29 alcohol).
    made = 17 * p + 17 * c + 37 * f + 8 * fib + 29 * alc
    if abs(made - kj) > max(60, 0.12 * kj): print("odd sum, left out:", name, kj, round(made)); left += 1; continue
    sv, brands = serves(ms, group); also = " ".join(sorted(brands) + [v for k, v in ALSO.items() if k in name.lower()]); n = tidy(name); top = 0
    if i in ours: n, a, s2 = ours[i]; also = (a + " " + also).strip(); sv = s2 or sv; top = 1
    foods.append([int(i), n, round(kj / 4.184), round(p, 1), round(c, 1), round(f, 1), sv, also, top, name])
missing = set(ours) - {str(x[0]) for x in foods}
assert not missing, missing
cnt = collections.Counter(x[1].lower() for x in foods)
for x in foods:   # two foods that came out with one name keep the survey's own
    if cnt[x[1].lower()] > 1 and not x[8]: x[1] = x[9].replace(", not further defined", ", any kind")
seen, out, order = set(), [], {k: n for n, k in enumerate(ours)}   # ours come in the order of names.txt: search shows them so
for x in sorted(foods, key=lambda x: (-x[8], order.get(str(x[0]), 0), x[0])):
    if x[1].lower() in seen: left += 1; continue
    seen.add(x[1].lower())
    o = {"id": x[0], "name": x[1], "kcal": x[2], "p": x[3], "c": x[4], "f": x[5], "serves": [{"name": n, "g": g} for n, g in x[6]]}
    words = set(re.findall(r"[a-z]+", x[1].lower())); al = " ".join(w for w in x[7].split() if w.lower() not in words)
    if al: o["also"] = al
    if x[8]: o["top"] = True
    out.append(o)
(here.parent / "ausnut.json").write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n")
print(len(out), "foods,", left, "left out,", sum(1 for o in out if not o["serves"]), "with no serve of their own")
