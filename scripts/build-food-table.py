#!/usr/bin/env python3
"""Writes the app's food table from FSANZ's AUSNUT 2023 files (docs/plan/research.md, Food data).

The files are named there with their addresses. They are not kept in this repository.
"""

import argparse
import collections
import decimal
import hashlib
import io
import json
import pathlib
import re
import sys
import zipfile
from xml.etree import ElementTree

NUTRIENTS_SHA256 = "374650afc59951009d5ddf48fe35f712467458eb07eef513ea9f54c8f110f317"
MEASURES_SHA256 = "58bee1204610efb72bb831dc7fb65acc23db540b51d056f83c6ac0ce84590475"
SOURCES = pathlib.Path(__file__).parents[1] / "Domain/Sources/Tracking"
TABLE = SOURCES / "Resources/foods.json"
# Retailers and filler that the source puts among a serve's descriptors.
DROPPED_WORDS = {"not further defined", "woolworths"}
SPREADSHEET = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"


def read_pinned(path, sha256):
    # The bytes that were checked are the bytes that are read.
    data = pathlib.Path(path).read_bytes()
    if hashlib.sha256(data).hexdigest() != sha256:
        sys.exit(f"{path}: not the expected file, its SHA-256 differs")
    return data


def most_kilojoules(rules=SOURCES / "Rules.swift"):
    """The app's limit per 100 g, so that a food above it is left out rather than refused."""
    found = re.search(r"\bmostEnergyPer100g = Energy\(kilojoules: ([0-9_]+)\)", rules.read_text())
    if not found:
        sys.exit(f"{rules}: no mostEnergyPer100g found")
    return int(found[1])


def sheet_rows(data):
    """The second sheet's rows from the fourth on, each as {header in row 3: text}."""
    with zipfile.ZipFile(io.BytesIO(data)) as book:
        shared = ElementTree.fromstring(book.read("xl/sharedStrings.xml"))
        strings = ["".join(t.text or "" for t in item.iter(f"{SPREADSHEET}t")) for item in shared]
        sheet = ElementTree.fromstring(book.read("xl/worksheets/sheet2.xml"))
    headers = {}
    for row in sheet.iter(f"{SPREADSHEET}row"):
        cells = {}
        for cell in row.findall(f"{SPREADSHEET}c"):
            value = cell.findtext(f"{SPREADSHEET}v", "")
            if cell.get("t") == "s":
                value = strings[int(value)]
            cells[cell.get("r").rstrip("0123456789")] = value
        if int(row.get("r")) == 3:
            headers = {column: text.strip() for column, text in cells.items()}
        elif int(row.get("r")) > 3:
            yield {header: cells.get(column, "") for column, header in headers.items()}


def shortened(name):
    name = re.sub(r",\s*(not further (defined|specified)|commercial)(?=\s*(,|\(|$))", "", name)
    return " ".join(name.split()).replace(" ,", ",").strip(" ,")


def names(full_names):
    """Each name shortened, except where that would give two foods the same one."""
    full_names = [name.strip() for name in full_names]
    chosen = [shortened(name) for name in full_names]
    while True:
        count = collections.Counter(name.lower() for name in chosen)
        clashing = [i for i, name in enumerate(chosen)
                    if count[name.lower()] > 1 and name != full_names[i]]
        if not clashing:
            return chosen
        for i in clashing:
            chosen[i] = full_names[i]


def rounded(text, places):
    """`text` in units of 10^-places, halves up."""
    return int(decimal.Decimal(text).scaleb(places).to_integral_value(decimal.ROUND_HALF_UP))


def label(measure):
    words = [" ".join(measure[f"Descriptor {i}"].split()).replace("diametre", "diameter")
             for i in (1, 2, 3)]
    volume = decimal.Decimal(measure["Volume"] or "0").normalize()
    if words[0] == "millilitres":
        return f"{volume:f} mL"
    text = "1 " + ", ".join(w for w in words if w and w.lower() not in DROPPED_WORDS)
    # The source puts 1 where it has no volume for a serve.
    return f"{text} ({volume:f} mL)" if volume > 0 and volume != 1 else text


def is_usual(measure):
    return any(re.fullmatch(r"(regular|medium)( sized?| \(.*\))?", measure[f"Descriptor {i}"].strip())
               for i in (1, 2, 3))


def cup(measures):
    """A 250 mL cup weighed by the source's density per mL, or nothing if it gives none."""
    per_ml = [m for m in measures
              if m["Descriptor 1"].strip() == "density" and m["Quantity"] == m["Volume"] == "1"
              and not any(m[f"Descriptor {i}"].strip() for i in (2, 3, 4))]
    if len(per_ml) != 1:
        return []
    return [["1 cup (250 mL)", rounded(decimal.Decimal(per_ml[0]["Gram amount"]) * 250, 1)]]


def takes_a_cup(survey_id, name):
    """Whether it is a drink as it is drunk, not something a drink is made up from."""
    # What a drink is made from says nothing about the drink itself.
    itself = re.split(r"\b(?:made (?:from|with)|from)\b", name)[0]
    # Major group 11 is the non-alcoholic drinks.
    return survey_id.startswith("11") and not re.search(r"\b(dry|powder|base|concentrate|mix)\b", itself)


def cup_before_tablespoon(measures):
    """Moves the first cup ahead of the first tablespoon, where it is not ahead already."""
    units = [m["Descriptor 1"].strip() for m in measures]
    if "cup" not in units or "tablespoon" not in units:
        return measures
    cup_at, spoon_at = units.index("cup"), units.index("tablespoon")
    if cup_at < spoon_at:
        return measures
    moved = measures[:cup_at] + measures[cup_at + 1:]
    moved.insert(spoon_at, measures[cup_at])
    return moved


def serves(measures, drink=False, cooked=False):
    """[label, tenths of a gram] pairs, the usual serve first."""
    real = [m for m in measures if m["Descriptor 1"].strip() != "density"]
    pairs = []
    # The sort keeps the source's order among the usual serves and among the others.
    real = sorted(real, key=lambda m: not is_usual(m))
    # A cooked food is more often served by the cup than by the spoon.
    if cooked and not any(map(is_usual, real)):
        real = cup_before_tablespoon(real)
    for measure in real:
        pair = [label(measure), rounded(measure["Gram amount"], 1)]
        if pair[1] > 0 and pair not in pairs:
            pairs.append(pair)
    return pairs or (cup(measures) if drink else []) + [["100 g", 1000]]


def build(foods, measures):
    """The table's text and the names left out, from (survey id, key, name, kJ) rows."""
    foods = sorted(foods)
    limit = most_kilojoules()
    kept = [food for food in foods if decimal.Decimal(food[3]) <= limit]
    left_out = [food[2].strip() for food in foods if food not in kept]
    final = names([food[2] for food in kept])
    groups = collections.defaultdict(list)
    for (survey_id, key, source_name, energy), name in zip(kept, final):
        drink = takes_a_cup(survey_id, source_name)
        cooked = bool(re.search(r"\bcooked\b", source_name, re.IGNORECASE))
        row = [key, name, rounded(energy, 0),
               serves(measures.get(survey_id, []), drink, cooked)]
        groups[survey_id[:2]].append(json.dumps(row, ensure_ascii=False, separators=(",", ":")))
    lines = ",\n".join(f"[{','.join(rows)}]" for rows in groups.values())
    return f"[\n{lines}\n]\n", left_out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("nutrients", help="AUSNUT 2023 - Food nutrient profiles.xlsx")
    parser.add_argument("measures", help="AUSNUT 2023 - Food measures.xlsx")
    parser.add_argument("--check", action="store_true", help="fail if the committed table differs")
    args = parser.parse_args()
    nutrients = read_pinned(args.nutrients, NUTRIENTS_SHA256)
    measure_data = read_pinned(args.measures, MEASURES_SHA256)
    # Joined by survey id: a few measure rows carry another food's public key.
    measures = collections.defaultdict(list)
    for row in sheet_rows(measure_data):
        measures[row["Survey ID"]].append(row)
    foods = [(row["Survey ID"], row["Public food key"], row["Food name"],
              row["Energy with dietary fibre (kJ)"]) for row in sheet_rows(nutrients)]
    text, left_out = build(foods, measures)
    for name in left_out:
        print(f"Left out, above {most_kilojoules():,} kJ per 100 g: {name}")
    if args.check:
        if not TABLE.is_file() or TABLE.read_bytes() != text.encode():
            sys.exit(f"{TABLE} differs from the source files")
    else:
        TABLE.parent.mkdir(parents=True, exist_ok=True)
        TABLE.write_bytes(text.encode())


if __name__ == "__main__":
    main()
