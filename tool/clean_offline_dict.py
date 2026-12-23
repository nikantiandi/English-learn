#!/usr/bin/env python3
"""Clean and enrich the bundled offline English-Chinese SQLite dictionary.

Priority-1 improvements:
1. Convert Traditional Chinese in `example_zh` to Simplified Chinese (via
   Windows LCMapStringEx + targeted disambiguation for 於/後/乾/藉).
2. Fix literal `\\r`, HTML tags (`<br />`, `<X>...<DDX>`), and remove
   confirmed typo stub entries (`accss`, `suprised`, `suprises`, `suprising`).
3. Fix systematic phonetic encoding corruptions (`^` -> `g`, `\\+ː` -> `əː`,
   `(?@)` -> `US: `, `əj` -> `əu`, `aj` -> `au`) and Chinese annotations.
4. De-noise core single-letter/Oxford-3000 entries and push `[计]/[医]/[化]/...`
   domain lines below general definitions on Oxford 3000 & exam-tagged entries.
5. Fix `lemmas` shadowing/wrong targets (`being -> be`, `abler -> abl`).
6. Replace explicit/off-putting Tatoeba examples attached to ordinary words
   (including the wrong Japanese name "Ai" example on `ai`).
7. Update modern high-frequency words and add missing ones (`smartphone`,
   `emoji`, `wi-fi`, `crypto`, `cryptocurrency`, `blockchain`, `chatgpt`).
8. Bump `meta.version` to `v2`, update counts, `VACUUM`, and re-compress.
"""

from __future__ import annotations

import ctypes
from ctypes import wintypes
import gzip
import os
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

DEFAULT_DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)
TARGET_VERSION = "v2"
EXPECTED_INPUT_VERSIONS = (None, "", "v1", "1")


def _read_meta_version(cur) -> str | None:
    try:
        row = cur.execute("SELECT value FROM meta WHERE key = 'version'").fetchone()
    except sqlite3.OperationalError:
        return None
    return row[0] if row else None

# Windows LCMapStringEx constants
_LCMAP_SIMPLIFIED_CHINESE = 0x02000000
_kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
_kernel32.LCMapStringEx.argtypes = [
    wintypes.LPCWSTR,
    wintypes.DWORD,
    wintypes.LPCWSTR,
    ctypes.c_int,
    wintypes.LPWSTR,
    ctypes.c_int,
    ctypes.c_void_p,
    ctypes.c_void_p,
    ctypes.c_long,
]
_kernel32.LCMapStringEx.restype = ctypes.c_int


def trad_to_simp(text: str) -> str:
    if not text:
        return text
    src_utf16 = text.encode("utf-16-le")
    src_units = len(src_utf16) // 2
    src_buf = (ctypes.c_wchar * src_units)()
    ctypes.memmove(src_buf, src_utf16, len(src_utf16))
    length = _kernel32.LCMapStringEx(
        "zh-CN",
        _LCMAP_SIMPLIFIED_CHINESE,
        src_buf,
        src_units,
        None,
        0,
        None,
        None,
        0,
    )
    if length <= 0:
        return text
    dst_buf = ctypes.create_unicode_buffer(length)
    written = _kernel32.LCMapStringEx(
        "zh-CN",
        _LCMAP_SIMPLIFIED_CHINESE,
        src_buf,
        src_units,
        dst_buf,
        length,
        None,
        None,
        0,
    )
    if written <= 0:
        return text
    out = ctypes.string_at(dst_buf, written * 2).decode("utf-16-le")
    # Targeted fixes for ambiguous characters LCMapStringEx leaves unchanged.
    out = out.replace("於", "于")
    out = out.replace("後", "后")
    out = out.replace("乾", "干")
    out = out.replace("藉口", "借口").replace("藉由", "借由")
    # Also fix Tatoeba Taiwanese animal pronoun occasionally seen with 後.
    out = out.replace("牠们", "它们").replace("牠", "它")
    return out


# Domain line detector for reordering on core words (keep general senses first).
_DOMAIN_PREFIX_RE = re.compile(
    r"^\[(?:计|医|化|机|法|电|经|建|军|航海|航空|农|生|植|动|矿|冶|纺|印|乐|物|数|哲|心|宗|史|地|天|汽|无线|电子|化工|机械|建筑)\]"
)

# Typo stub entries confirmed to have zero lemma references.
_TYPO_DELETE_KEYS = ("accss", "suprised", "suprises", "suprising")

# Explicit overrides for single-letter & noisy Oxford-3000 headwords.
_ENTRY_UPDATES: dict[str, dict[str, object]] = {
    "a": {
        "phonetic": "ə; eɪ",
        "translation": "art. 一个；某一（不定冠词）\nn. 字母 A；第一；甲等",
        "example": "She bought a new notebook for her English class.",
        "example_zh": "她为英语课买了一本新笔记本。",
    },
    "b": {
        "phonetic": "biː",
        "translation": "n. 字母 B；第二；乙等",
    },
    "c": {
        "phonetic": "siː",
        "translation": "n. 字母 C；丙等；C 语言\nabbr. 摄氏度（°C）；世纪（c.）",
    },
    "d": {
        "phonetic": "diː",
        "translation": "n. 字母 D；第四；丁等",
    },
    "e": {
        "phonetic": "iː",
        "translation": "n. 字母 E；第五；戊等",
    },
    "f": {
        "phonetic": "ef",
        "translation": "n. 字母 F；不及格（成绩）",
    },
    "g": {
        "phonetic": "dʒiː",
        "translation": "n. 字母 G\nabbr. 克（g）；千兆（G）",
    },
    "h": {
        "phonetic": "eɪtʃ",
        "translation": "n. 字母 H\nabbr. 小时（h）",
    },
    "i": {
        "phonetic": "aɪ",
        "translation": "pron. 我\nn. 字母 I；罗马数字 1",
    },
    "k": {
        "phonetic": "keɪ",
        "translation": "n. 字母 K\nabbr. 千（k）；千米/千克（前缀）",
    },
    "l": {
        "phonetic": "el",
        "translation": "n. 字母 L；大号（L 码）\nabbr. 升（L）",
    },
    "m": {
        "phonetic": "em",
        "translation": "n. 字母 M；中号（M 码）\nabbr. 米（m）；百万（M）",
    },
    "n": {
        "phonetic": "en",
        "translation": "n. 字母 N\nabbr. 名词（n.）；北（N）",
    },
    "o": {
        "phonetic": "əʊ",
        "translation": "n. 字母 O；零（读音）\ninterj. 啊；哦（同 oh）",
    },
    "p": {
        "phonetic": "piː",
        "translation": "n. 字母 P；便士（pence）\nabbr. 页（p.）",
    },
    "q": {
        "phonetic": "kjuː",
        "translation": "n. 字母 Q",
    },
    "r": {
        "phonetic": "ɑː(r)",
        "translation": "n. 字母 R",
    },
    "s": {
        "phonetic": "es",
        "translation": "n. 字母 S；小号（S 码）\nabbr. 秒（s）；南（S）",
    },
    "t": {
        "phonetic": "tiː",
        "translation": "n. 字母 T；T 恤；丁字形物",
    },
    "u": {
        "phonetic": "juː",
        "translation": "n. 字母 U；U 形物\na. （英国电影）老少皆宜的",
    },
    "v": {
        "phonetic": "viː",
        "translation": "n. 字母 V；V 形物\nabbr. 动词（v.）；伏特（V）",
    },
    "w": {
        "phonetic": "ˈdʌbljuː",
        "translation": "n. 字母 W\nabbr. 瓦特（W）；西（W）",
    },
    "x": {
        "phonetic": "eks",
        "translation": "n. 字母 X；未知数；乘号；叉号",
    },
    "y": {
        "phonetic": "waɪ",
        "translation": "n. 字母 Y；Y 形物",
    },
    "z": {
        "phonetic": "zed; US: ziː",
        "translation": "n. 字母 Z",
    },
    # Noisy Oxford 3000 entries whose first/only line was a domain tag.
    "cm": {
        "phonetic": "ˌsiːˈem",
        "translation": "abbr. 厘米（centimetre / centimeter）",
    },
    "km": {
        "phonetic": "ˌkeɪˈem",
        "translation": "abbr. 千米；公里（kilometre / kilometer）",
    },
    "mg": {
        "phonetic": "ˌemˈdʒiː",
        "translation": "abbr. 毫克（milligram）",
    },
    "pt": {
        "phonetic": "paɪnt; ˌpiːˈtiː",
        "translation": "abbr. 品脱（pint）；点；部分（part）",
    },
    "upsetting": {
        "phonetic": "ʌpˈsetɪŋ",
        "translation": "a. 令人心烦的；使人难过的\nv. 使心烦；打翻（upset 的现在分词）",
    },
    "remaining": {
        "phonetic": "rɪˈmeɪnɪŋ",
        "translation": "a. 剩下的；剩余的\nv. 保持；留下（remain 的现在分词）",
    },
    "swearing": {
        "phonetic": "ˈsweərɪŋ",
        "translation": "n. 说脏话；咒骂；发誓\nv. 发誓；咒骂（swear 的现在分词）",
    },
    "trading": {
        "phonetic": "ˈtreɪdɪŋ",
        "translation": "n. 贸易；交易；经商\nv. 交易；交换（trade 的现在分词）",
    },
    "illegally": {
        "phonetic": "ɪˈliːɡəli",
        "translation": "adv. 非法地；不合法地；违法地",
    },
    # Being should not be shadowed by `be`.
    "being": {
        "phonetic": "ˈbiːɪŋ",
        "translation": "n. 存在；生命；生物；人\nv. 是；存在（be 的现在分词）",
    },
    # Modern high-frequency words with missing/outdated senses or phonetics.
    "app": {
        "word": "app",
        "phonetic": "æp",
        "translation": "n. 应用程序；手机应用（application 的缩写）",
        "en_definition": "n. a software application, especially one downloaded to a mobile device",
        "example": "What's your favorite iPad app?",
        "example_zh": "你最喜欢的 iPad 应用是什么？",
    },
    "ai": {
        "word": "AI",
        "phonetic": "ˌeɪˈaɪ",
        "translation": "abbr. 人工智能（Artificial Intelligence）",
        "en_definition": "n. the simulation of human intelligence processes by computer systems",
        "example": "AI tools are helping students practice English every day.",
        "example_zh": "人工智能工具正在帮助学生每天练习英语。",
    },
    "llm": {
        "word": "LLM",
        "phonetic": "ˌel el ˈem",
        "translation": "abbr. 大语言模型（Large Language Model）；法学硕士（Master of Laws）",
        "en_definition": "n. a large language model trained on vast text datasets to understand and generate human language",
        "example": "Modern chatbots are powered by large language models (LLMs).",
        "example_zh": "现代聊天机器人由大语言模型（LLM）驱动。",
    },
    "podcast": {
        "phonetic": "ˈpɒdkɑːst; US: ˈpɑːdkæst",
        "translation": "n. 播客\nv. 制作或发布播客",
        "en_definition": "n. a digital audio program available on the internet for streaming or download",
        "example": "I listen to an English podcast on my way to work.",
        "example_zh": "我在上班路上听英语播客。",
    },
    "wifi": {
        "word": "Wi-Fi",
        "phonetic": "ˈwaɪfaɪ",
        "translation": "n. 无线局域网；无线网络",
        "en_definition": "n. a wireless networking technology that lets devices connect to the internet",
        "example": "Does this cafe offer free Wi-Fi?",
        "example_zh": "这家咖啡馆提供免费 Wi-Fi 吗？",
    },
    "influencer": {
        "phonetic": "ˈɪnfluənsə(r)",
        "translation": "n. 网红；博主；有影响力的人；意见领袖",
        "en_definition": "n. a person with the ability to influence potential buyers or followers on social media",
        "example": "Many young brands collaborate with social media influencers.",
        "example_zh": "许多年轻品牌与社交媒体博主合作。",
    },
    "vibe": {
        "phonetic": "vaɪb",
        "translation": "n. 氛围；感觉；气场\nv. （口语）契合；产生共鸣",
        "en_definition": "n. a person's emotional state or the atmosphere of a place as communicated to and felt by others",
        "example": "This place gives me a really bad vibe.",
        "example_zh": "这个地方给我的感觉很不好。",
    },
    "burnout": {
        "phonetic": "ˈbɜːnaʊt; US: ˈbɜːrnaʊt",
        "translation": "n. 职业倦怠；精力耗尽；身心疲惫\n（亦指）烧尽；熄火",
        "en_definition": "n. physical or mental collapse caused by overwork or prolonged stress",
        "example": "Taking regular breaks helps prevent burnout.",
        "example_zh": "定期休息有助于预防职业倦怠。",
    },
    "ghosting": {
        "phonetic": "ˈɡəʊstɪŋ; US: ˈɡoʊstɪŋ",
        "translation": "n. （口语）突然失联；冷暴力断联\n（技术）重影；拖影",
        "en_definition": "n. the practice of ending a personal relationship by suddenly cutting off all communication",
        "example": "Ghosting someone is often more hurtful than giving an honest reply.",
        "example_zh": "突然失联往往比坦诚回复更伤人。",
    },
    "lockdown": {
        "phonetic": "ˈlɒkdaʊn; US: ˈlɑːkdaʊn",
        "translation": "n. 封锁；封控；居家限制（亦指对囚犯的禁闭）",
        "en_definition": "n. a state of isolation or restricted access instituted as a security or public health measure",
        "example": "Many offices switched to remote work during the lockdown.",
        "example_zh": "封控期间许多办公室改为远程办公。",
    },
    "streaming": {
        "phonetic": "ˈstriːmɪŋ",
        "translation": "n. 流媒体（服务/播放）；在线播放\na. 流式传输的",
        "en_definition": "n. the continuous transmission of audio or video over the internet",
        "example": "My parents say that YouTube and streaming services cheapen the magic of film.",
        "example_zh": "我父母说 YouTube 和流媒体服务削弱了电影的魅力。",
    },
    "selfie": {
        "phonetic": "ˈselfi",
        "translation": "n. 自拍照",
        "en_definition": "n. a photograph that one has taken of oneself, typically with a smartphone",
        "example": "They stopped to take a selfie in front of the museum.",
        "example_zh": "他们在博物馆前停下来拍了张自拍。",
    },
    "binge": {
        "phonetic": "bɪndʒ",
        "translation": "n. 放纵；狂欢；暴饮暴食；连看（剧集）\nv. 狂吃；沉迷；刷剧（如 binge-watch）",
        "en_definition": "n. a period of excessive indulgence in an activity such as eating, drinking, or watching TV",
        "example": "I spent the whole weekend bingeing a new drama series.",
        "example_zh": "我整个周末都在刷一部新剧。",
    },
    "meme": {
        "phonetic": "miːm",
        "translation": "n. 梗；表情包；网络迷因；文化基因",
        "en_definition": "n. a humorous image, video, or piece of text that spreads rapidly on the internet",
        "example": "Images and videos are transformed into gifs and memes.",
        "example_zh": "图片和视频会被做成动图和表情包。",
    },
    "algorithm": {
        "phonetic": "ˈælɡərɪðəm",
        "translation": "n. 算法；计算规则",
    },
    "sustainability": {
        "phonetic": "səˌsteɪnəˈbɪləti",
        "translation": "n. 可持续性；环保可持续能力",
        "example": "Sustainability has become a top priority for the company.",
        "example_zh": "可持续发展已成为该公司的首要任务。",
    },
    "decarbonize": {
        "phonetic": "diːˈkɑːbənaɪz; US: diːˈkɑːrbənaɪz",
        "translation": "vt. 使脱碳；减少碳排放",
    },
    # Phonetics containing Chinese annotations.
    "baruch": {"phonetic": "bəˈruːk; US: ˈbɛrək"},
    "carlotta": {"phonetic": "kɑːˈlɒtə; kɑːrˈlɔːttɑː"},
    "doth": {"phonetic": "dʌθ; dəθ"},
    "theologer": {"phonetic": "ˈθiːəlɒɡ; ˈθiəlɔːɡ"},
    # Replace explicit/NSFW Tatoeba examples attached to ordinary words.
    "shorten": {
        "example": "We decided to shorten the meeting to thirty minutes.",
        "example_zh": "我们决定把会议缩短到三十分钟。",
    },
    "oral": {
        "example": "She is preparing for her oral English exam tomorrow.",
        "example_zh": "她正在准备明天的英语口语考试。",
    },
    "taco": {
        "example": "Let's grab a quick taco for lunch.",
        "example_zh": "午饭我们随便吃个墨西哥卷饼吧。",
    },
    "insanity": {
        "example": "Working twelve hours a day every week is pure insanity.",
        "example_zh": "每周每天工作十二个小时简直是疯了。",
    },
    "buddies": {
        "example": "Tom and I have been study buddies since freshman year.",
        "example_zh": "我和汤姆从大一开始就是学习搭子。",
    },
    "double-glaze": {
        "example": "They plan to double-glaze all the windows before winter.",
        "example_zh": "他们计划在冬天来临前给所有窗户装上双层玻璃。",
    },
    "double-glazing": {
        "example": "Double-glazing helps keep the room warm and quiet.",
        "example_zh": "双层玻璃能让房间保持温暖和安静。",
    },
    "sucked": {
        "example": "The vacuum cleaner sucked up all the dust from the rug.",
        "example_zh": "吸尘器吸走了地毯上的所有灰尘。",
    },
    "shits": {
        "example": None,
        "example_zh": None,
    },
}

_NEW_ENTRIES: list[tuple] = [
    # (key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh)
    (
        "smartphone",
        "smartphone",
        "ˈsmɑːtfəʊn; US: ˈsmɑːrtfoʊn",
        "n. 智能手机",
        "n. a mobile phone that performs many of the functions of a computer",
        None,
        0,
        0,
        "s:smartphones",
        "Nearly everyone carries a smartphone nowadays.",
        "现在几乎每个人都随身带着智能手机。",
    ),
    (
        "emoji",
        "emoji",
        "ɪˈməʊdʒi; US: ɪˈmoʊdʒi",
        "n. 绘文字；表情符号",
        "n. a small digital image or icon used to express an idea or emotion in electronic messages",
        None,
        0,
        0,
        "s:emojis",
        "She ended the text message with a smiling emoji.",
        "她在短信末尾加了一个笑脸表情。",
    ),
    (
        "wi-fi",
        "Wi-Fi",
        "ˈwaɪfaɪ",
        "n. 无线局域网；无线网络",
        "n. a wireless networking technology that lets devices connect to the internet",
        None,
        0,
        0,
        None,
        "The hotel provides free Wi-Fi in all guest rooms.",
        "酒店在所有客房内提供免费 Wi-Fi。",
    ),
    (
        "crypto",
        "crypto",
        "ˈkrɪptəʊ; US: ˈkrɪptoʊ",
        "n. 加密货币（cryptocurrency 的简称）",
        "n. informal short form of cryptocurrency",
        None,
        0,
        0,
        None,
        "He warned beginners to be cautious when investing in crypto.",
        "他提醒新手投资加密货币要谨慎。",
    ),
    (
        "cryptocurrency",
        "cryptocurrency",
        "ˌkrɪptəʊˈkʌrənsi; US: ˌkrɪptoʊˈkɜːrənsi",
        "n. 加密货币；数字货币",
        "n. a digital currency secured by cryptography and typically operating on a decentralized network",
        None,
        0,
        0,
        "s:cryptocurrencies",
        "Central banks are studying the impact of cryptocurrency on finance.",
        "各国央行正在研究加密货币对金融的影响。",
    ),
    (
        "blockchain",
        "blockchain",
        "ˈblɒktʃeɪn; US: ˈblɑːktʃeɪn",
        "n. 区块链",
        "n. a decentralized digital ledger that records transactions across many computers",
        None,
        0,
        0,
        "s:blockchains",
        "Blockchain technology is used to verify digital records.",
        "区块链技术被用来验证数字记录。",
    ),
    (
        "chatgpt",
        "ChatGPT",
        "ˌtʃæt dʒiː piː ˈtiː",
        "n. OpenAI 推出的生成式人工智能聊天机器人",
        "n. a generative AI chatbot developed by OpenAI based on large language models",
        None,
        0,
        0,
        None,
        "Many developers use ChatGPT to brainstorm ideas and debug code.",
        "许多开发者使用 ChatGPT 激发思路和调试代码。",
    ),
]

_NEW_LEMMAS: list[tuple[str, str]] = [
    ("abler", "able"),
    ("smartphones", "smartphone"),
    ("emojis", "emoji"),
    ("cryptocurrencies", "cryptocurrency"),
    ("blockchains", "blockchain"),
]

_BAD_LEMMAS_TO_DELETE = ("being",)


def clean_html_and_cr(text: str) -> str:
    if "\r" not in text and "\\r" not in text and "<" not in text:
        return text
    out = text.replace("\\r\n", "\n").replace("\r\n", "\n").replace("\\r", "\n").replace("\r", "\n")
    out = re.sub(r"<br\s*/?>", "\n", out, flags=re.IGNORECASE)
    out = out.replace("<X>", "; ").replace("<DDX>", "; ")
    out = re.sub(r"\n{2,}", "\n", out)
    out = re.sub(r"[ \t]+;", ";", out)
    return out.strip()


def reorder_domain_lines(translation: str) -> tuple[str, bool]:
    lines = [ln.strip() for ln in translation.split("\n") if ln.strip()]
    if len(lines) <= 1:
        return translation, False
    general = [ln for ln in lines if not _DOMAIN_PREFIX_RE.match(ln)]
    domain = [ln for ln in lines if _DOMAIN_PREFIX_RE.match(ln)]
    if not general or not domain:
        return translation, False
    reordered = "\n".join(general + domain)
    return reordered, reordered != "\n".join(lines)


def fix_phonetic(ph: str) -> str:
    out = ph
    out = out.replace("^", "g")
    out = re.sub(r"\\+ː", "əː", out)
    out = out.replace("(?@)", "US:")
    out = out.replace("əj", "əu")
    out = out.replace("aj", "au")
    return out


def clean_dictionary(gz_path: Path) -> None:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")

    with tempfile.TemporaryDirectory(prefix="clean_offline_dict_") as tmpdir:
        db_path = Path(tmpdir) / "offline_dict.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())

        conn = sqlite3.connect(str(db_path))
        try:
            cur = conn.cursor()
            current_version = _read_meta_version(cur)
            if current_version not in EXPECTED_INPUT_VERSIONS:
                raise RuntimeError(
                    f"clean_offline_dict.py expects the v1 source dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py to apply only "
                    "the missing stages"
                )

            stats = {
                "example_zh_converted": 0,
                "translation_format_fixed": 0,
                "domain_lines_reordered": 0,
                "phonetic_fixed": 0,
                "typo_deleted": 0,
                "entries_updated": 0,
                "entries_inserted": 0,
                "lemmas_deleted_shadow": 0,
                "lemmas_deleted_person": 0,
                "lemmas_upserted": 0,
            }

            # 1. Convert Traditional Chinese in example_zh to Simplified Chinese.
            zh_rows = cur.execute(
                "SELECT key, example_zh FROM entries WHERE example_zh IS NOT NULL AND TRIM(example_zh) != ''"
            ).fetchall()
            zh_updates: list[tuple[str, str]] = []
            for key, zh in zh_rows:
                conv = trad_to_simp(zh)
                if conv != zh:
                    zh_updates.append((conv, key))
            if zh_updates:
                cur.executemany(
                    "UPDATE entries SET example_zh = ? WHERE key = ?",
                    zh_updates,
                )
                stats["example_zh_converted"] = len(zh_updates)

            # 2. Fix literal \r and HTML tags in translation.
            tr_rows = cur.execute(
                "SELECT key, translation, tags, oxford FROM entries"
            ).fetchall()
            tr_fmt_updates: list[tuple[str, str]] = []
            tr_reorder_updates: list[tuple[str, str]] = []
            for key, tr, tags, oxford in tr_rows:
                new_tr = clean_html_and_cr(tr)
                if new_tr != tr:
                    tr_fmt_updates.append((new_tr, key))
                is_core = (oxford == 1) or bool(tags and tags.strip())
                if is_core:
                    reordered, changed = reorder_domain_lines(new_tr)
                    if changed:
                        tr_reorder_updates.append((reordered, key))
            if tr_fmt_updates:
                cur.executemany(
                    "UPDATE entries SET translation = ? WHERE key = ?",
                    tr_fmt_updates,
                )
                stats["translation_format_fixed"] = len(tr_fmt_updates)
            if tr_reorder_updates:
                cur.executemany(
                    "UPDATE entries SET translation = ? WHERE key = ?",
                    tr_reorder_updates,
                )
                stats["domain_lines_reordered"] = len(tr_reorder_updates)

            # 3. Fix systematic phonetic encoding corruptions.
            ph_rows = cur.execute(
                "SELECT key, phonetic FROM entries WHERE phonetic IS NOT NULL"
            ).fetchall()
            ph_updates: list[tuple[str, str]] = []
            for key, ph in ph_rows:
                fixed = fix_phonetic(ph)
                if fixed != ph:
                    ph_updates.append((fixed, key))
            if ph_updates:
                cur.executemany(
                    "UPDATE entries SET phonetic = ? WHERE key = ?",
                    ph_updates,
                )
                stats["phonetic_fixed"] = len(ph_updates)

            # 4. Delete confirmed typo stub entries.
            for bad_key in _TYPO_DELETE_KEYS:
                cur.execute("DELETE FROM entries WHERE key = ?", (bad_key,))
                stats["typo_deleted"] += cur.rowcount

            # 5. Apply curated overrides for single letters, noisy Oxford 3000,
            #    modern words, Chinese phonetics, and explicit Tatoeba examples.
            entry_keys = {row[0] for row in cur.execute("SELECT key FROM entries")}
            missing_update_keys = sorted(set(_ENTRY_UPDATES) - entry_keys)
            if missing_update_keys:
                raise AssertionError(
                    f"_ENTRY_UPDATES keys missing from entries: {missing_update_keys}"
                )
            for key, fields in _ENTRY_UPDATES.items():
                cols = list(fields.keys())
                vals = [fields[c] for c in cols]
                set_clause = ", ".join(f"{c} = ?" for c in cols)
                cur.execute(
                    f"UPDATE entries SET {set_clause} WHERE key = ?",
                    (*vals, key),
                )
                stats["entries_updated"] += cur.rowcount

            # 6. Insert missing modern words.
            cur.executemany(
                """
                INSERT OR REPLACE INTO entries
                (key, word, phonetic, translation, en_definition, tags, collins, oxford, exchange, example, example_zh)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                _NEW_ENTRIES,
            )
            stats["entries_inserted"] = len(_NEW_ENTRIES)

            # 7. Fix shadowed/erroneous lemma mappings.
            for bad_inf in _BAD_LEMMAS_TO_DELETE:
                cur.execute("DELETE FROM lemmas WHERE inflected = ?", (bad_inf,))
                stats["lemmas_deleted_shadow"] += cur.rowcount

            person_lemmas = cur.execute(
                """
                SELECT l.inflected, l.lemma, e.translation
                FROM lemmas l
                JOIN entries e ON e.key = l.lemma
                WHERE e.translation LIKE '%男子名%'
                   OR e.translation LIKE '%女子名%'
                   OR e.translation LIKE '%[人名]%'
                """
            ).fetchall()
            person_to_delete: list[tuple[str,]] = []
            for inf, lem, lt in person_lemmas:
                if not re.search(r"(?:^|\n)\s*(?:n|v|vt|vi|a|adj|adv)\.\s*(?!\()", lt):
                    person_to_delete.append((inf,))
            if person_to_delete:
                cur.executemany(
                    "DELETE FROM lemmas WHERE inflected = ?", person_to_delete
                )
                stats["lemmas_deleted_person"] = len(person_to_delete)

            cur.executemany(
                "INSERT OR REPLACE INTO lemmas (inflected, lemma) VALUES (?, ?)",
                _NEW_LEMMAS,
            )
            stats["lemmas_upserted"] = len(_NEW_LEMMAS)
            entry_keys = {row[0] for row in cur.execute("SELECT key FROM entries")}
            missing_lemma_targets = sorted(
                {lemma for _, lemma in _NEW_LEMMAS} - entry_keys
            )
            if missing_lemma_targets:
                raise AssertionError(
                    f"_NEW_LEMMAS targets missing from entries: {missing_lemma_targets}"
                )

            # 8. Update meta table counts & version tag.
            entry_count = cur.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
            example_count = cur.execute(
                "SELECT COUNT(*) FROM entries WHERE example IS NOT NULL AND TRIM(example) != ''"
            ).fetchone()[0]
            lemma_count = cur.execute("SELECT COUNT(*) FROM lemmas").fetchone()[0]
            cur.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                [
                    ("version", TARGET_VERSION),
                    ("entry_count", str(entry_count)),
                    ("example_count", str(example_count)),
                    ("lemma_count", str(lemma_count)),
                ],
            )

            conn.commit()
            cur.execute("VACUUM")
            conn.commit()
        finally:
            conn.close()

        raw_bytes = db_path.read_bytes()
        compressed = gzip.compress(raw_bytes, compresslevel=9, mtime=0)
        tmp_gz = gz_path.with_suffix(".gz.tmp")
        tmp_gz.write_bytes(compressed)
        os.replace(tmp_gz, gz_path)

        print("Cleanup stats:")
        for k, v in stats.items():
            print(f"  {k}: {v}")
        print(f"Final meta: version={TARGET_VERSION}, entries={entry_count}, examples={example_count}, lemmas={lemma_count}")
        print(f"Size: raw={len(raw_bytes):,} bytes, gz={len(compressed):,} bytes")


def main() -> int:
    gz_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_DICT_GZ
    clean_dictionary(gz_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
