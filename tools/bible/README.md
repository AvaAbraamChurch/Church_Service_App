# Bible text asset

`assets/bible/bible_ar_svd.json.gz` is the Arabic Bible (Van Dyck, with
diacritics) from **St-Takla.org**:
https://st-takla.org/Bibles/Download-Arabic-Bible-Doc.html
(zip: `www.St-Takla.org___Arabic-Bible-with-Diacritics.zip`, 73 `.doc` files).

75 books (66 + deuterocanonical: Tobit, Judith, Additions to Esther, Wisdom,
Sirach, Baruch, Additions to Daniel, 1–2 Maccabees; Psalm 151 merged into
Psalms as chapter 151) — 35,794 verses. ~1.7 MB gzipped, ~8 MB JSON.

## Regenerate

```bash
# 1. unzip the St-Takla zip, then convert .doc -> UTF-8 .txt with LibreOffice
soffice --headless --convert-to "txt:Text (encoded):UTF8" --outdir txt *.doc
# 2. parse into JSON (+ .json.gz)
python3 tools/bible/parse_bible.py txt assets/bible/bible_ar_svd
```

The parser prints per-book chapter/verse counts; they match the Van Dyck
numbering (e.g. Neh 7 has 74 verses, 3 John has 15). Source fixes applied
(see `FIXUPS` in the script): Matthew 17 — the "26" verse marker is missing
in the source. Sirach 29:16–17 are blank in the source and are skipped.

## JSON shape

```json
{"version":1,"source":"…","books":[
  {"id":"JHN","testament":"NT","deutero":false,
   "chapters":[{"n":3,"t":"optional psalm title","v":[[16,"لأَنَّهُ هكَذَا…"]]}]}]}
```

Book ids/names/abbreviations live in `lib/core/models/bible/bible_book_info.dart`.
