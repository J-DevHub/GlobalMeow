#!/usr/bin/env python3
"""
GlobalMeow Wordbook Data Pipeline

Converts open-source dictionary / wordbook sources (e.g., kajweb/dict JSON lines
or ECDICT CSV) into GlobalMeow's local-first wordbook bundle format
(assets/data/wordbooks_en.json).

Usage:
  python3 tools/build_wordbooks.py --input path/to/CET4_T.json \
      --book-id cet4 --title "CET-4 四级核心" --cover assets/covers/cet4.jpg \
      --output assets/data/wordbooks_en_full.json

Schema supports future multilingual expansion via `lang_code` (en/de/es/ja)
and `content_type` (word/slang/sentence/video).
"""

import argparse
import json
import re
from pathlib import Path


def slug_id(lang: str, headword: str) -> str:
    clean = re.sub(r"[^a-z0-9]+", "_", headword.strip().lower()).strip("_")
    return f"{lang}_{clean}"


def parse_kajweb_line(line: str, book_id: str, lang: str = "en") -> dict | None:
    raw = json.loads(line)
    head = (raw.get("headWord") or "").strip()
    if not head:
        return None
    content = (raw.get("content") or {}).get("word", {}).get("content", {})
    uk = content.get("ukphone", "")
    us = content.get("usphone", "")
    trans = content.get("trans") or []
    pos = trans[0].get("pos", "") if trans else ""
    zh = "；".join(t.get("tranCn", "") for t in trans if t.get("tranCn"))
    en = trans[0].get("tranOther", "") if trans else ""

    examples = []
    for s in ((content.get("sentence") or {}).get("sentences") or [])[:3]:
        if s.get("sContent"):
            examples.append({
                "sentence": s["sContent"].strip(),
                "translation_zh": (s.get("sCn") or "").strip(),
                "source_tag": "例句",
            })

    related = []
    for syno in ((content.get("syno") or {}).get("synos") or [])[:2]:
        for hw in (syno.get("hwds") or [])[:3]:
            w = (hw.get("w") or "").strip()
            if w and w.lower() != head.lower():
                related.append({
                    "term": w,
                    "relation_type": "synonym",
                    "note_zh": (syno.get("tran") or "").strip(),
                })

    return {
        "id": slug_id(lang, head),
        "lang_code": lang,
        "content_type": "word",
        "headword": head,
        "phonetic_uk": f"/{uk}/" if uk and not uk.startswith("/") else uk,
        "phonetic_us": f"/{us}/" if us and not us.startswith("/") else us,
        "part_of_speech": f"{pos}." if pos and not pos.endswith(".") else pos,
        "meaning_zh": zh,
        "definition_en": en,
        "frequency_rank": raw.get("wordRank", 0),
        "books": [book_id],
        "examples": examples,
        "related": related[:5],
    }


def main():
    parser = argparse.ArgumentParser(description="Build GlobalMeow wordbook JSON bundle")
    parser.add_argument("--input", required=True, help="Input JSONL file (kajweb/dict format)")
    parser.add_argument("--book-id", required=True, help="Target wordbook id")
    parser.add_argument("--title", required=True, help="Wordbook title")
    parser.add_argument("--cover", default="assets/covers/allmix.jpg", help="Cover asset path")
    parser.add_argument("--lang", default="en", help="Language code (default: en)")
    parser.add_argument("--output", required=True, help="Output JSON path")
    args = parser.parse_args()

    in_path = Path(args.input)
    words = []
    with in_path.open("r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            item = parse_kajweb_line(line, args.book_id, args.lang)
            if item:
                words.append(item)

    bundle = {
        "schema_version": 1,
        "lang_code": args.lang,
        "wordbooks": [{
            "id": args.book_id,
            "lang_code": args.lang,
            "category": "custom",
            "title": args.title,
            "subtitle": f"{len(words)} words",
            "description": f"Imported from {in_path.name}",
            "cover_asset": args.cover,
            "accent_hex": "#5B6AF0",
            "level_tag": args.book_id.upper(),
            "word_count": len(words),
            "sort_order": 99,
        }],
        "words": words,
    }

    out_path = Path(args.output)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", encoding="utf-8") as f:
        json.dump(bundle, f, ensure_ascii=False, indent=2)
    print(f"Wrote {len(words)} words to {out_path}")


if __name__ == "__main__":
    main()
