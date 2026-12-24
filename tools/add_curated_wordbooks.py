#!/usr/bin/env python3
"""
Add 4 curated wordbooks to GlobalMeow's assets/data/dict_en.db.gz using ECDICT:
  - oxford  (category: domain) — ECDICT oxford == 1
  - collins (category: domain) — ECDICT collins >= 4
  - travel  (category: domain) — Curated travel/airport/hotel/dining/sightseeing vocab
  - gaokao  (category: exam)   — ECDICT 'gk' tag

Usage:
  python3 tools/add_curated_wordbooks.py --csv /path/to/ecdict.csv
"""

import argparse
import csv
import gzip
import os
import re
import sqlite3
import tempfile
from pathlib import Path

TRAVEL_KEYWORDS_ZH = [
    "旅行", "旅游", "机场", "航班", "登机", "行李", "托运", "护照", "签证", "海关",
    "入境", "出境", "酒店", "旅馆", "宾馆", "民宿", "预订", "前台", "退房", "入住",
    "套房", "早餐", "地铁", "火车", "高铁", "渡轮", "出租车", "巴士", "站台", "换乘",
    "售票", "往返", "单程", "景点", "观光", "导游", "博物馆", "美术馆", "海滩", "度假",
    "纪念品", "地图", "路线", "十字路口", "右转", "左转", "餐馆", "菜单", "点餐", "账单",
    "小费", "咖啡厅", "免税", "汇率", "外币", "兑换", "刷卡", "保险", "急诊", "药店",
    "候机", "延误", "改签", "航站楼", "安全带", "救生衣", "时差", "退税", "青年旅舍",
    "露营", "徒步", "门票", "游轮", "缆车", "租车", "加油站", "停车场", "导航", "航线",
]

TRAVEL_SEED_WORDS = {
    "airport", "airline", "airplane", "aisle", "arrival", "attraction", "backpack",
    "baggage", "bakery", "balcony", "boarding", "booking", "border", "breakfast",
    "brochure", "budget", "buffet", "bus", "cabin", "cafe", "camera", "camp",
    "cancel", "carriage", "cash", "cashier", "castle", "cathedral", "check-in",
    "checkout", "cinema", "climate", "coast", "coach", "compass", "concierge",
    "confirm", "connection", "consulate", "coupon", "crosswalk", "cruise", "currency",
    "customs", "delay", "departure", "deposit", "destination", "detour", "dining",
    "direction", "discount", "downtown", "duty-free", "embassy", "emergency",
    "entrance", "escalator", "exchange", "excursion", "exit", "express", "fare",
    "ferry", "festival", "flight", "fork", "fountain", "gallery", "gate", "guide",
    "guidebook", "harbor", "highway", "hiking", "holiday", "hospital", "hostel",
    "hotel", "immigration", "information", "insurance", "island", "itinerary",
    "jet lag", "journey", "junction", "keycard", "kilometer", "landmark", "laundry",
    "layover", "leftover", "lobby", "location", "locker", "lounge", "luggage", "map",
    "market", "menu", "metro", "mile", "minibar", "monument", "motel", "museum",
    "napkin", "navigate", "neighborhood", "nightlife", "nonstop", "ocean", "one-way",
    "outlet", "overlook", "package", "palace", "park", "parking", "pass", "passenger",
    "passport", "pathway", "pedestrian", "pharmacy", "photo", "picnic", "pickup",
    "pillow", "platform", "plaza", "plug", "pool", "port", "postcard", "price",
    "queue", "railway", "receipt", "reception", "refund", "reservation", "resort",
    "restaurant", "restroom", "return", "route", "round-trip", "runway", "safari",
    "safe", "schedule", "scenery", "seat", "seatbelt", "security", "service",
    "shuttle", "sidewalk", "sightseeing", "sign", "sim", "single", "souvenir", "spa",
    "spicy", "square", "station", "stopover", "street", "suburb", "subway", "suitcase",
    "sunscreen", "supermarket", "sunset", "swim", "takeoff", "taxi", "temple",
    "terminal", "ticket", "timetable", "tip", "toilet", "toll", "tour", "tourist",
    "towel", "traffic", "trail", "train", "transfer", "transit", "translate",
    "travel", "trip", "trolley", "tunnel", "umbrella", "underground", "upgrade",
    "vacation", "valid", "valet", "vegetarian", "venue", "view", "village", "visa",
    "visit", "visitor", "voucher", "voyage", "waiter", "waitress", "walk", "wallet",
    "water", "weather", "weekend", "welcome", "wifi", "window", "zoo",
}

def parse_int(v: str) -> int:
    try:
        return int(v)
    except Exception:
        return 0

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--csv", required=True)
    parser.add_argument("--db-gz", default="assets/data/dict_en.db.gz")
    args = parser.parse_args()

    db_gz = Path(args.db_gz)
    csv_path = Path(args.csv)

    with gzip.open(db_gz, "rb") as f:
        raw_db = f.read()

    fd, tmp_db = tempfile.mkstemp(suffix=".db")
    os.write(fd, raw_db)
    os.close(fd)

    try:
        con = sqlite3.connect(tmp_db)
        cur = con.cursor()

        # Map lowercase headword -> (word_id, meaning_zh, frequency_rank)
        word_map: dict[str, tuple[str, str, int]] = {}
        for wid, hw, zh, freq in cur.execute(
            "SELECT id, headword, meaning_zh, frequency_rank FROM words"
        ).fetchall():
            if not hw:
                continue
            hl = hw.lower()
            if hl not in word_map:
                word_map[hl] = (wid, zh or "", freq or 99999)

        oxford_ids: list[tuple[int, str]] = []
        collins_ids: list[tuple[int, str]] = []
        gaokao_ids: list[tuple[int, str]] = []
        travel_candidates: dict[str, int] = {}

        # Seed travel words first
        for sw in TRAVEL_SEED_WORDS:
            if sw in word_map:
                wid, _, freq = word_map[sw]
                travel_candidates[wid] = freq

        kw_re = re.compile("|".join(re.escape(k) for k in TRAVEL_KEYWORDS_ZH))

        with csv_path.open("r", encoding="utf-8", newline="") as f:
            for row in csv.DictReader(f):
                w = (row.get("word") or "").strip()
                if not w:
                    continue
                wl = w.lower()
                info = word_map.get(wl)
                if not info:
                    continue
                wid, zh, db_freq = info
                collins = parse_int(row.get("collins") or "")
                oxford = parse_int(row.get("oxford") or "")
                frq = parse_int(row.get("frq") or "")
                bnc = parse_int(row.get("bnc") or "")
                tags = set((row.get("tag") or "").split())
                rank = frq if frq > 0 else (bnc if bnc > 0 else db_freq)

                if oxford == 1:
                    oxford_ids.append((rank, wid))
                if collins >= 4:
                    collins_ids.append((rank, wid))
                if "gk" in tags:
                    gaokao_ids.append((rank, wid))
                if (
                    wid not in travel_candidates
                    and (collins >= 1 or oxford == 1 or (0 < rank <= 25000))
                    and " " not in w
                    and w[0].islower()
                    and kw_re.search(zh)
                ):
                    travel_candidates[wid] = rank

        def dedup_sorted(items: list[tuple[int, str]]) -> list[str]:
            seen = set()
            out = []
            for _, wid in sorted(items, key=lambda x: (x[0], x[1])):
                if wid not in seen:
                    seen.add(wid)
                    out.append(wid)
            return out

        oxford_list = dedup_sorted(oxford_ids)
        collins_list = dedup_sorted(collins_ids)
        gaokao_list = dedup_sorted(gaokao_ids)
        travel_list = [
            wid for wid, _ in sorted(travel_candidates.items(), key=lambda x: (x[1], x[0]))
        ]

        books = [
            (
                "oxford",
                "en",
                "domain",
                "牛津核心 Oxford",
                "牛津 3000 高频核心词",
                "精选牛津英语核心词表（Oxford 3000），覆盖阅读、听力与口语最常用基础表达，适合打底与查漏补缺。",
                "assets/covers/oxford.jpg",
                "#2C6CB0",
                "Oxford",
                len(oxford_list),
                2,
            ),
            (
                "collins",
                "en",
                "domain",
                "柯林斯高频 Collins",
                "外刊与口语 4-5 星核心词",
                "选自柯林斯词频 4～5 星高频词汇，覆盖英美剧、新闻与日常交流中最常见的地道表达。",
                "assets/covers/collins.jpg",
                "#0D9488",
                "Collins",
                len(collins_list),
                3,
            ),
            (
                "travel",
                "en",
                "domain",
                "旅游出行 Travel",
                "机场、酒店、交通与景点",
                "精选出国旅行高频词汇，涵盖值机托运、过海关、酒店入住、问路乘车、餐厅点单与应急就医。",
                "assets/covers/travel.jpg",
                "#D97706",
                "Travel",
                len(travel_list),
                4,
            ),
            (
                "gaokao",
                "en",
                "exam",
                "高考英语核心",
                "高中课标与高考真题词",
                "覆盖高中英语课标与历年高考高频核心词汇，打通四级之前的入门进阶阶梯。",
                "assets/covers/gaokao.jpg",
                "#DC6B4A",
                "B1",
                len(gaokao_list),
                8,
            ),
        ]

        book_words_map = {
            "oxford": oxford_list,
            "collins": collins_list,
            "travel": travel_list,
            "gaokao": gaokao_list,
        }

        for b in books:
            bid = b[0]
            cur.execute("DELETE FROM wordbook_words WHERE wordbook_id = ?", (bid,))
            cur.execute(
                """
                INSERT OR REPLACE INTO wordbooks (
                  id, lang_code, category, title, subtitle, description,
                  cover_asset, accent_hex, level_tag, word_count, sort_order
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                b,
            )
            cur.executemany(
                "INSERT OR IGNORE INTO wordbook_words (wordbook_id, word_id, sort_order) VALUES (?, ?, ?)",
                [(bid, wid, idx + 1) for idx, wid in enumerate(book_words_map[bid])],
            )

        con.commit()
        cur.execute("VACUUM")
        con.commit()

        total_books = cur.execute("SELECT COUNT(*) FROM wordbooks").fetchone()[0]
        con.close()

        with open(tmp_db, "rb") as src, gzip.open(db_gz, "wb", compresslevel=9) as dst:
            while True:
                chunk = src.read(1024 * 1024)
                if not chunk:
                    break
                dst.write(chunk)

        print(f"oxford={len(oxford_list)}")
        print(f"collins={len(collins_list)}")
        print(f"travel={len(travel_list)}")
        print(f"gaokao={len(gaokao_list)}")
        print(f"total_wordbooks={total_books}")
        print(f"gz_db_mb={db_gz.stat().st_size / 1024 / 1024:.2f}")
    finally:
        if os.path.exists(tmp_db):
            os.unlink(tmp_db)


if __name__ == "__main__":
    main()
