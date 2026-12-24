#!/usr/bin/env python3
"""
GlobalMeow Curated ECDICT Expansion Script

Expands assets/data/dict_en.db.gz using skywind3000/ECDICT while preserving
100% of existing words, examples, related_words, and the 16 curated wordbooks.

Selection policy (high quality, low noise):
  1. All missing terms referenced by related_words (fixes dead derivative links).
  2. Any remaining entry with Chinese translation AND (Collins / Oxford / BNC / FRQ / exam tag).
  3. Clean lowercase single words (len <= 24) that have phonetic + English definition + Chinese translation.

Also adds a COLLATE NOCASE index on words(headword) for fast < 2ms lookups.

Usage:
  python3 tools/expand_dict_ecdict.py --csv /path/to/ecdict.csv
"""

import argparse
import csv
import gzip
import os
import re
import sqlite3
import tempfile
from pathlib import Path

EXAM_TAGS = {"zk", "gk", "cet4", "cet6", "ky", "ielts", "toefl", "gre"}
POS_RE = re.compile(r"^([a-z]+\.)\s*", re.IGNORECASE)


def slug_id(headword: str) -> str:
    clean = re.sub(r"[^a-z0-9]+", "_", headword.strip().lower()).strip("_")
    return f"en_{clean or 'w'}"


def parse_pos(translation: str, pos_field: str) -> str:
    m = POS_RE.match(translation)
    if m:
        return m.group(1).lower()
    if pos_field:
        first = pos_field.split("/")[0].split(":")[0].strip()
        if first:
            return first if first.endswith(".") else f"{first}."
    return ""


def clean_text(raw: str) -> str:
    return raw.replace("\\n", "\n").strip()


def format_phonetic(raw: str) -> str:
    p = raw.strip()
    if not p:
        return ""
    if p.startswith("/") and p.endswith("/"):
        return p
    return f"/{p}/"


def format_meaning_zh(translation: str) -> str:
    lines = [ln.strip() for ln in clean_text(translation).splitlines() if ln.strip()]
    # Strip leading pos tags on lines like "n. xxx" only lightly by joining with "；"
    return "；".join(lines[:4])


def format_def_en(definition: str) -> str:
    lines = [ln.strip() for ln in clean_text(definition).splitlines() if ln.strip()]
    return lines[0] if lines else ""


def parse_int(val: str) -> int:
    try:
        return int(val)
    except Exception:
        return 0


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--csv", required=True, help="Path to ECDICT ecdict.csv")
    parser.add_argument(
        "--db-gz",
        default="assets/data/dict_en.db.gz",
        help="Path to GlobalMeow dict_en.db.gz",
    )
    args = parser.parse_args()

    db_gz = Path(args.db_gz)
    csv_path = Path(args.csv)
    if not db_gz.exists():
        raise SystemExit(f"dict_en.db.gz not found: {db_gz}")
    if not csv_path.exists():
        raise SystemExit(f"ecdict.csv not found: {csv_path}")

    with gzip.open(db_gz, "rb") as f:
        raw_db = f.read()

    fd, tmp_db = tempfile.mkstemp(suffix=".db")
    os.write(fd, raw_db)
    os.close(fd)

    try:
        con = sqlite3.connect(tmp_db)
        cur = con.cursor()

        existing_ids = {r[0] for r in cur.execute("SELECT id FROM words").fetchall()}
        existing_words = {
            r[0].lower() for r in cur.execute("SELECT headword FROM words").fetchall() if r[0]
        }
        rel_terms = {
            r[0].lower()
            for r in cur.execute("SELECT DISTINCT term FROM related_words").fetchall()
            if r[0]
        }

        added_rel = 0
        added_freq = 0
        added_clean = 0
        batch = []

        with csv_path.open("r", encoding="utf-8", newline="") as f:
            reader = csv.DictReader(f)
            for row in reader:
                word = (row.get("word") or "").strip()
                if not word:
                    continue
                wl = word.lower()
                if wl in existing_words:
                    continue

                tr_raw = row.get("translation") or ""
                meaning_zh = format_meaning_zh(tr_raw)
                if not meaning_zh:
                    continue

                is_rel = wl in rel_terms
                collins = parse_int(row.get("collins") or "")
                oxford = parse_int(row.get("oxford") or "")
                bnc = parse_int(row.get("bnc") or "")
                frq = parse_int(row.get("frq") or "")
                tags = set((row.get("tag") or "").split())
                phon = format_phonetic(row.get("phonetic") or "")
                def_en = format_def_en(row.get("definition") or "")

                keep_reason = None
                if is_rel:
                    keep_reason = "rel"
                elif collins > 0 or oxford == 1 or bnc > 0 or frq > 0 or (tags & EXAM_TAGS):
                    keep_reason = "freq"
                elif phon and len(def_en) >= 8 and word[0].islower() and " " not in word and len(word) <= 24:
                    keep_reason = "clean"

                if keep_reason is None:
                    continue

                base_id = slug_id(word)
                wid = base_id
                suffix = 2
                while wid in existing_ids:
                    wid = f"{base_id}_{suffix}"
                    suffix += 1
                existing_ids.add(wid)
                existing_words.add(wl)

                pos = parse_pos(clean_text(tr_raw), row.get("pos") or "")
                freq_rank = frq if frq > 0 else (bnc if bnc > 0 else (50000 if keep_reason == "rel" else 90000))

                batch.append(
                    (
                        wid,
                        "en",
                        "word",
                        word,
                        phon,
                        phon,
                        pos,
                        meaning_zh,
                        def_en,
                        freq_rank,
                    )
                )
                if keep_reason == "rel":
                    added_rel += 1
                elif keep_reason == "freq":
                    added_freq += 1
                else:
                    added_clean += 1

        cur.executemany(
            """
            INSERT OR IGNORE INTO words (
              id, lang_code, content_type, headword,
              phonetic_uk, phonetic_us, part_of_speech,
              meaning_zh, definition_en, frequency_rank
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            batch,
        )
        cur.execute(
            "CREATE INDEX IF NOT EXISTS idx_words_headword_nocase ON words (headword COLLATE NOCASE)"
        )
        con.commit()
        cur.execute("VACUUM")
        con.commit()

        final_words = cur.execute("SELECT COUNT(*) FROM words").fetchone()[0]
        still_missing = len(rel_terms - existing_words)
        con.close()

        new_raw_size = os.path.getsize(tmp_db)
        with open(tmp_db, "rb") as src, gzip.open(db_gz, "wb", compresslevel=9) as dst:
            while True:
                chunk = src.read(1024 * 1024)
                if not chunk:
                    break
                dst.write(chunk)
        new_gz_size = db_gz.stat().st_size

        print(f"added_rel={added_rel}")
        print(f"added_freq={added_freq}")
        print(f"added_clean={added_clean}")
        print(f"final_words={final_words}")
        print(f"remaining_missing_rel={still_missing}")
        print(f"raw_db_mb={new_raw_size / 1024 / 1024:.2f}")
        print(f"gz_db_mb={new_gz_size / 1024 / 1024:.2f}")
    finally:
        if os.path.exists(tmp_db):
            os.unlink(tmp_db)


if __name__ == "__main__":
    main()
