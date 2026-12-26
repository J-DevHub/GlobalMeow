#!/usr/bin/env python3
"""Curates standalone English phrasebooks into assets/data/dict_en.db.gz.

Adds 4 phrasebooks with category='phrase':
  1. phr_verbs    — 高频动词短语 (Phrasal Verbs)
  2. phr_idioms   — 地道英语习语 (English Idioms, from IdiomKB)
  3. phr_daily    — 日常交际短语 (Everyday Phrases)
  4. phr_business — 商务职场短语 (Business & Work Phrases)

Reuses existing word_id in dict.words when a phrase already exists so the DB stays compact.
"""
import csv
import gzip
import hashlib
import json
import os
import re
import shutil
import sqlite3
import tempfile

SCRATCH_DIR = "/home/antigravity/.gemini/jetski/brain/v1/default/jetski_remote_agents_3p_devbox/ede350cc-fc49-4769-a130-ef42fca642dd/scratch"
ECDICT_CSV = os.path.join(SCRATCH_DIR, "ecdict.csv")
IDIOMKB_JSON = os.path.join(SCRATCH_DIR, "en_idiom_meaning.json")
DICT_GZ = "assets/data/dict_en.db.gz"

JARGON_RE = re.compile(
    r"\[(?:化|医|法|机|电|计|生|地|农|建|军|物|数|矿|冶|纺|船|海|航|药|解|植|动|昆|鱼|鸟|天|音|体|宗|哲|心|语|逻|邮|印|摄|建|水|林|牧|渔|食|糖|酒|盐|煤|油|气|核|光|磁|热|声|力|测|控|材|环|交|铁|公|商|财|银|证|保|税|审|统)\]"
)
CLEAN_PHRASE_RE = re.compile(r"^[a-z][a-z'\- ]{2,42}[a-z]$")

COMMON_VERBS = {
    "act", "add", "agree", "ask", "back", "be", "bear", "beat", "blow", "break",
    "bring", "build", "burn", "call", "calm", "care", "carry", "catch", "check",
    "cheer", "clean", "clear", "close", "come", "count", "cover", "cross", "cut",
    "deal", "die", "do", "draw", "dress", "drop", "end", "face", "fall", "feel",
    "figure", "fill", "find", "fit", "fix", "focus", "follow", "get", "give", "go",
    "grow", "hand", "hang", "head", "hear", "help", "hold", "keep", "kick", "knock",
    "know", "lay", "lead", "learn", "leave", "let", "lie", "live", "lock", "look",
    "make", "mark", "meet", "mess", "miss", "mix", "move", "open", "pass", "pay",
    "pick", "play", "point", "pull", "push", "put", "reach", "read", "rely", "ring",
    "roll", "run", "save", "see", "sell", "send", "set", "settle", "show", "shut",
    "sign", "sit", "sleep", "slip", "slow", "sort", "speak", "speed", "stand", "start",
    "stay", "step", "stick", "stop", "switch", "take", "talk", "tear", "tell", "think",
    "throw", "tie", "try", "turn", "use", "wait", "wake", "walk", "warm", "wash",
    "watch", "wear", "win", "wipe", "work", "wrap", "write",
}

PARTICLES = {
    "about", "across", "after", "against", "along", "apart", "around", "aside",
    "at", "away", "back", "behind", "by", "down", "for", "forward", "from", "in",
    "into", "of", "off", "on", "out", "over", "round", "through", "to", "together",
    "under", "up", "with", "without",
}

DAILY_STARTERS = {
    "a", "all", "an", "any", "as", "at", "be", "both", "by", "each", "even", "every",
    "few", "for", "from", "in", "just", "little", "more", "most", "much", "my", "no",
    "not", "nothing", "now", "of", "on", "once", "one", "only", "or", "other", "our",
    "out", "over", "so", "some", "such", "that", "the", "this", "to", "under", "up",
    "very", "what", "when", "with", "without", "your",
}

BUSINESS_KEYWORDS = (
    "公司", "市场", "合同", "交易", "会议", "项目", "客户", "销售", "利润", "成本",
    "投资", "预算", "管理", "合作", "责任", "期限", "协议", "财务", "报告", "业绩",
    "业务", "企业", "商业", "谈判", "订单", "风险", "收益", "资产", "员工", "职位",
    "部门", "效率", "方案", "策略", "目标", "交付", "供应", "采购", "审批", "流程",
)


def clean_zh(raw: str) -> str:
    txt = (raw or "").replace("\\n", "；").replace("\n", "；").strip()
    txt = re.sub(r"\s+", " ", txt)
    txt = re.sub(r"；+", "；", txt).strip("；;,， ")
    if len(txt) > 90:
        parts = [p.strip() for p in re.split(r"[；;]", txt) if p.strip()]
        out = []
        length = 0
        for p in parts:
            if length + len(p) > 75 and out:
                break
            out.append(p)
            length += len(p) + 1
        txt = "；".join(out)
    return txt


def is_good_phrase(text: str, zh: str) -> bool:
    if not CLEAN_PHRASE_RE.match(text):
        return False
    tokens = text.split()
    if len(tokens) < 2 or len(tokens) > 5:
        return False
    if not zh or len(zh) < 2 or not re.search(r"[\u4e00-\u9fff]", zh):
        return False
    if JARGON_RE.search(zh):
        return False
    if re.search(r"\b(?:sb|sth|oneself|etc)\b", text):
        return False
    return True


def make_id(headword: str) -> str:
    h = hashlib.sha1(headword.lower().encode("utf-8")).hexdigest()[:12]
    return f"phr_{h}"


def main():
    with tempfile.TemporaryDirectory() as td:
        db_path = os.path.join(td, "dict.db")
        with gzip.open(DICT_GZ, "rb") as fi, open(db_path, "wb") as fo:
            shutil.copyfileobj(fi, fo)

        conn = sqlite3.connect(db_path)
        cur = conn.cursor()

        # Index existing headwords (lowercased -> id)
        existing_map = {}
        for wid, hw in cur.execute("SELECT id, headword FROM words"):
            existing_map[hw.strip().lower()] = wid
        print(f"Existing words: {len(existing_map)}")

        def ensure_word(headword: str, zh: str, en_def: str, pos: str, content_type: str = "phrase") -> str:
            key = headword.strip().lower()
            if key in existing_map:
                return existing_map[key]
            wid = make_id(key)
            cur.execute(
                """
                INSERT OR IGNORE INTO words
                (id, lang_code, content_type, headword, phonetic_uk, phonetic_us, part_of_speech, meaning_zh, definition_en, frequency_rank)
                VALUES (?, 'en', ?, ?, '', '', ?, ?, ?, 0)
                """,
                (wid, content_type, headword.strip(), pos, zh, en_def),
            )
            existing_map[key] = wid
            return wid

        # 1. Curate idioms from IdiomKB
        idioms = []
        with open(IDIOMKB_JSON, encoding="utf-8") as f:
            raw_idioms = json.load(f)
        seen_idioms = set()
        for item in raw_idioms:
            hw = (item.get("idiom") or "").strip().lower()
            zh = clean_zh(item.get("zh_meaning") or "")
            en = (item.get("en_meaning") or "").strip()
            if hw in seen_idioms:
                continue
            if not is_good_phrase(hw, zh) or len(hw.split()) > 5:
                continue
            if not en:
                continue
            seen_idioms.add(hw)
            idioms.append((hw, zh, en))
        idioms = idioms[:1800]
        print(f"Curated idioms (IdiomKB): {len(idioms)}")

        # 2. Scan ecdict.csv for phrasal verbs, daily phrases, business phrases
        verbs = []
        daily = []
        business = []
        seen_ec = set()

        with open(ECDICT_CSV, encoding="utf-8", errors="replace") as f:
            r = csv.DictReader(f)
            for row in r:
                hw = (row.get("word") or "").strip()
                if not hw or hw[0].isupper() or " " not in hw:
                    continue
                key = hw.lower()
                if key in seen_ec:
                    continue
                tokens = key.split()
                if not (2 <= len(tokens) <= 4):
                    continue
                zh_raw = row.get("translation") or ""
                zh = clean_zh(zh_raw)
                if not is_good_phrase(key, zh):
                    continue
                en_def = clean_zh(row.get("definition") or "")
                seen_ec.add(key)

                # Phrasal verb heuristic: common verb + particle
                if tokens[0] in COMMON_VERBS and tokens[1] in PARTICLES:
                    if len(tokens) == 2 or (len(tokens) == 3 and tokens[2] in PARTICLES):
                        verbs.append((key, zh, en_def))
                        continue

                # Business phrases
                if any(k in zh for k in BUSINESS_KEYWORDS) and len(business) < 800:
                    business.append((key, zh, en_def))
                    continue

                # Everyday prepositional / fixed phrases
                if tokens[0] in DAILY_STARTERS and 2 <= len(tokens) <= 4:
                    # Prefer concise common expressions
                    if len(tokens) >= 3 or (tokens[0] in {"at", "by", "for", "in", "of", "on", "to", "as", "no", "up"}):
                        daily.append((key, zh, en_def))

        # Prioritize shorter, cleaner phrases (preferring entries with English definitions or common lengths)
        verbs.sort(key=lambda x: (0 if x[2] else 1, len(x[0]), x[0]))
        daily.sort(key=lambda x: (0 if x[2] else 1, len(x[0]), x[0]))
        business.sort(key=lambda x: (0 if x[2] else 1, len(x[0]), x[0]))

        verbs = verbs[:900]
        daily = daily[:900]
        business = business[:600]

        print(f"Curated phrasal verbs: {len(verbs)}")
        print(f"Curated daily phrases: {len(daily)}")
        print(f"Curated business phrases: {len(business)}")

        # Ensure essential ultra-common phrasal verbs are definitely present
        essential_verbs = [
            ("give up", "放弃；戒掉", "to stop trying to do something"),
            ("take off", "起飞；脱下；（事业）腾飞", "to leave the ground; to remove clothing; to suddenly become successful"),
            ("turn on", "打开（电源/开关）", "to start a machine or light using a switch"),
            ("turn off", "关掉（电源/开关）", "to stop a machine or light using a switch"),
            ("look forward to", "期待；盼望", "to feel pleased and excited about something that is going to happen"),
            ("figure out", "弄清楚；想出", "to understand or solve something"),
            ("put off", "推迟；拖延", "to delay doing something until a later time"),
            ("run out of", "用完；耗尽", "to finish or use all of something"),
            ("pick up", "捡起；接人；学会", "to lift; to collect someone; to learn informally"),
            ("carry out", "执行；实施", "to do and complete a task or plan"),
            ("break down", "出故障；崩溃；分解", "to stop working; to lose control; to divide into parts"),
            ("make up", "编造；和好；组成", "to invent a story; to become friends again; to form"),
            ("work out", "锻炼；解决；奏效", "to exercise; to solve; to be successful"),
            ("find out", "发现；查明", "to discover a fact or piece of information"),
            ("set up", "建立；设置；安排", "to start a business, system, or arrangement"),
            ("come across", "偶然遇到；给人的印象", "to find by chance"),
            ("get along with", "与……相处融洽", "to have a good relationship with someone"),
            ("keep up with", "跟上；不落后", "to move or progress at the same speed as someone"),
            ("as well as", "以及；和……一样", "in addition to; and also"),
            ("in terms of", "就……而言；在……方面", "with regard to a particular aspect"),
        ]
        existing_verb_keys = {k for k, _, _ in verbs}
        for hw, zh, en in reversed(essential_verbs):
            if hw not in existing_verb_keys:
                verbs.insert(0, (hw, zh, en))
                existing_verb_keys.add(hw)

        phrasebooks = [
            (
                "phr_verbs",
                "phrase",
                "高频动词短语",
                "动词 + 介/副词核心搭配",
                "精选高频英语动词短语（Phrasal Verbs），覆盖日常口语与读写中最常用的动词组合。",
                "assets/covers/phr_verbs.jpg",
                "#4F46E5",
                "Verbs",
                101,
                verbs,
                "phr.",
                "phrase",
            ),
            (
                "phr_idioms",
                "phrase",
                "地道英语习语",
                "母语者高频习惯表达",
                "精选 IdiomKB 开源英语习语库，包含中英文双解释义，帮你读懂地道表达背后的真实含义。",
                "assets/covers/phr_idioms.jpg",
                "#D97706",
                "Idioms",
                102,
                idioms,
                "idiom",
                "idiom",
            ),
            (
                "phr_daily",
                "phrase",
                "日常交际短语",
                "高频固定搭配与连接词组",
                "精选日常生活、邮件与口语交流中最常见的固定短语与过渡表达。",
                "assets/covers/phr_daily.jpg",
                "#0D9488",
                "Daily",
                103,
                daily,
                "phr.",
                "phrase",
            ),
            (
                "phr_business",
                "phrase",
                "商务职场短语",
                "办公沟通与项目高频词组",
                "覆盖会议沟通、项目推进、商务谈判与财务管理的高频职场短语。",
                "assets/covers/phr_business.jpg",
                "#475569",
                "Work",
                104,
                business,
                "phr.",
                "phrase",
            ),
        ]

        # Clear any previous run of these phrasebooks idempotently
        for pb in phrasebooks:
            pb_id = pb[0]
            cur.execute("DELETE FROM wordbook_words WHERE wordbook_id = ?", (pb_id,))
            cur.execute("DELETE FROM wordbooks WHERE id = ?", (pb_id,))

        for pb_id, cat, title, subtitle, desc, cover, accent, tag, order, entries, pos, ctype in phrasebooks:
            seen_ids = set()
            inserted = 0
            for idx, (hw, zh, en) in enumerate(entries):
                wid = ensure_word(hw, zh, en, pos, ctype)
                if wid in seen_ids:
                    continue
                seen_ids.add(wid)
                cur.execute(
                    "INSERT OR IGNORE INTO wordbook_words (wordbook_id, word_id, sort_order) VALUES (?, ?, ?)",
                    (pb_id, wid, inserted),
                )
                inserted += 1
            cur.execute(
                """
                INSERT INTO wordbooks
                (id, lang_code, category, title, subtitle, description, cover_asset, accent_hex, level_tag, word_count, sort_order)
                VALUES (?, 'en', ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (pb_id, cat, title, subtitle, desc, cover, accent, tag, inserted, order),
            )
            print(f"Inserted phrasebook {pb_id}: {inserted} phrases")

        total_words = cur.execute("SELECT COUNT(*) FROM words").fetchone()[0]
        total_books = cur.execute("SELECT COUNT(*) FROM wordbooks").fetchone()[0]
        conn.commit()
        cur.execute("VACUUM")
        conn.close()

        raw_mb = os.path.getsize(db_path) / (1024 * 1024)
        with open(db_path, "rb") as fi, gzip.open(DICT_GZ, "wb", compresslevel=9) as fo:
            shutil.copyfileobj(fi, fo)
        gz_mb = os.path.getsize(DICT_GZ) / (1024 * 1024)
        print(f"Done! total_words={total_words}, total_books={total_books}, raw={raw_mb:.2f}MB, gzipped={gz_mb:.2f}MB")


if __name__ == "__main__":
    main()
