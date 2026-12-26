#!/usr/bin/env python3
"""Matches real bilingual EN-ZH example sentences into dict.examples for all phrases
in the 4 standalone phrasebooks (`category = 'phrase'`).

Priority order:
  1. Existing sentences already in dict.examples (Simplified Chinese, high quality)
  2. Tatoeba EN-ZH Simplified Chinese corpus (cmn_sen_db_2.tsv, 63k pairs)
  3. Tatoeba EN-ZH corpus (tatoeba_pairs.tsv, 76k pairs)

Matches strictly on word boundaries so the app's inline sentence blanking always works!
"""
import gzip
import os
import re
import shutil
import sqlite3
import tempfile
from collections import defaultdict

SCRATCH = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/ede350cc-fc49-4769-a130-ef42fca642dd/scratch"
TATOEBA_TSV = os.path.join(SCRATCH, "tatoeba_pairs.tsv")
CMN_SIMP_TSV = os.path.join(SCRATCH, "cmn_sen_db_2.tsv")
DICT_GZ = "assets/data/dict_en.db.gz"

WORD_RE = re.compile(r"[a-z']+")


def load_corpus(existing_examples):
    """Returns list of (en_sentence, zh_translation, source_tag, priority) deduplicated."""
    corpus = []
    seen_en = set()

    def add(en, zh, tag, prio):
        en_c = (en or "").strip()
        zh_c = (zh or "").strip()
        if not en_c or not zh_c:
            return
        if len(en_c) < 12 or len(en_c) > 130:
            return
        if not re.search(r"[\u4e00-\u9fff]", zh_c):
            return
        key = en_c.lower()
        if key in seen_en:
            return
        seen_en.add(key)
        corpus.append((en_c, zh_c, tag, prio))

    # 1. Existing dict.examples (highest priority, clean Simplified Chinese)
    for en, zh in existing_examples:
        add(en, zh, "dict", 0)

    # 2. Tatoeba EN-ZH pairs (human-translated, natural English)
    if os.path.exists(TATOEBA_TSV):
        with open(TATOEBA_TSV, encoding="utf-8-sig", errors="replace") as f:
            for line in f:
                parts = line.rstrip("\r\n").split("\t")
                if len(parts) >= 4:
                    add(parts[3], parts[1], "tatoeba", 1)

    # 3. Simplified Chinese Tatoeba pairs (fallback)
    if os.path.exists(CMN_SIMP_TSV):
        with open(CMN_SIMP_TSV, encoding="utf-8-sig", errors="replace") as f:
            for line in f:
                parts = line.rstrip("\r\n").split("\t")
                if len(parts) >= 5:
                    add(parts[4], parts[1], "tatoeba_zh", 2)

    return corpus


def main():
    with tempfile.TemporaryDirectory() as td:
        db_path = os.path.join(td, "dict.db")
        with gzip.open(DICT_GZ, "rb") as fi, open(db_path, "wb") as fo:
            shutil.copyfileobj(fi, fo)

        conn = sqlite3.connect(db_path)
        cur = conn.cursor()

        # Optional opencc for converting Traditional Chinese in tatoeba_pairs.tsv to Simplified
        conv = None
        try:
            from opencc import OpenCC
            conv = OpenCC("t2s")
        except Exception:
            conv = None

        phrases = cur.execute(
            """
            SELECT DISTINCT w.id, w.headword
            FROM words w
            INNER JOIN wordbook_words ww ON ww.word_id = w.id
            INNER JOIN wordbooks wb ON wb.id = ww.wordbook_id
            WHERE wb.category = 'phrase'
            """
        ).fetchall()
        print(f"Total unique phrases in phrasebooks: {len(phrases)}")

        already_have = set(
            r[0]
            for r in cur.execute(
                """
                SELECT DISTINCT e.word_id
                FROM examples e
                INNER JOIN wordbook_words ww ON ww.word_id = e.word_id
                INNER JOIN wordbooks wb ON wb.id = ww.wordbook_id
                WHERE wb.category = 'phrase'
                """
            ).fetchall()
        )
        print(f"Already have examples: {len(already_have)}")

        existing_examples = cur.execute("SELECT sentence, translation_zh FROM examples").fetchall()
        corpus = load_corpus(existing_examples)
        print(f"Total unique bilingual sentences loaded: {len(corpus)}")

        # Build fast inverted index: first_word -> list of (en_lower, en, zh, tag, prio)
        by_word = defaultdict(list)
        for idx, (en, zh, tag, prio) in enumerate(corpus):
            toks = set(WORD_RE.findall(en.lower()))
            for t in toks:
                by_word[t].append(idx)

        # Match up to 2 best natural sentences per phrase
        inserted = 0
        matched_phrases = 0
        unmatched = []

        for wid, hw in phrases:
            if wid in already_have:
                matched_phrases += 1
                continue
            hw_clean = hw.strip().lower()
            tokens = WORD_RE.findall(hw_clean)
            if not tokens:
                continue

            # Intersect posting lists across all tokens of the phrase (super fast!)
            posting_lists = [by_word.get(t, []) for t in set(tokens)]
            if any(not pl for pl in posting_lists):
                unmatched.append((wid, hw))
                continue
            posting_lists.sort(key=len)
            candidates = set(posting_lists[0])
            for pl in posting_lists[1:]:
                candidates.intersection_update(pl)
                if not candidates:
                    break

            if not candidates:
                unmatched.append((wid, hw))
                continue

            pat = re.compile(r"\b" + re.escape(hw_clean) + r"\b", re.IGNORECASE)
            hits = []
            for idx in candidates:
                en, zh, tag, prio = corpus[idx]
                if pat.search(en):
                    # Score: prefer dict/tatoeba over fallback, and concise sentences (30-80 chars)
                    len_score = abs(len(en) - 52)
                    hits.append((prio, len_score, en, zh, tag))

            if not hits:
                unmatched.append((wid, hw))
                continue

            hits.sort(key=lambda x: (x[0], x[1]))
            matched_phrases += 1
            for _, _, en, zh, tag in hits[:2]:
                if conv is not None and tag == "tatoeba":
                    zh = conv.convert(zh)
                cur.execute(
                    """
                    INSERT INTO examples (word_id, sentence, translation_zh, source_tag)
                    VALUES (?, ?, ?, ?)
                    """,
                    (wid, en, zh, tag),
                )
                inserted += 1

        conn.commit()
        cur.execute("VACUUM")
        conn.close()

        print(f"Matched phrases with real bilingual sentences: {matched_phrases}/{len(phrases)}")
        print(f"Unmatched phrases: {len(unmatched)}")
        print(f"Total new example rows inserted: {inserted}")
        print(f"Sample unmatched: {[hw for _, hw in unmatched[:15]]}")

        with open(db_path, "rb") as fi, gzip.open(DICT_GZ, "wb", compresslevel=9) as fo:
            shutil.copyfileobj(fi, fo)
        gz_mb = os.path.getsize(DICT_GZ) / (1024 * 1024)
        raw_mb = os.path.getsize(db_path) / (1024 * 1024)
        print(f"Updated {DICT_GZ}: raw={raw_mb:.2f}MB, gzipped={gz_mb:.2f}MB")


if __name__ == "__main__":
    main()
