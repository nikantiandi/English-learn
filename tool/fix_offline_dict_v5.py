#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Apply P0 data fixes to offline_dict.sqlite.gz -> v5.

P0 scope (data correctness and trustworthiness of the built-in dictionary):

1. Lemma redirects that shadow independent senses
   - Drops `lemmas` rows for homographs / lexicalized plurals & gerunds whose
     own entry carries a meaning the base word does not cover (e.g. leaves,
     lives, axes, bases, analyses, abode, known, spent, bleeding, grounds,
     times). Affected entries get an explicit base-form note where missing.
   - Retargets a handful of demonstrably wrong redirects (bathed -> bathe,
     feeding -> feed, tinged -> tinge, aches -> ache, ...).

2. Broken / misleading core entries
   - Rewrites the 48 exam/Oxford entries whose translation started with a
     domain tag such as `[计]` / `[医]` / `[经]` (affordable, discography,
     overriding, ...), plus the IELTS plural entries `mills`, `rivers`,
     `tours` whose translations only contained person/place names.

3. Phonetics
   - Curates genre / squirrel / colonel / affordable.
   - Normalizes bare short `i` to `ɪ` while preserving `iː`, word-final /i/
     and `i` before vowels (e.g. abbreviation /əˌbriːviˈeɪʃən/).
   - Backfills the 155 core (TOEFL / GRE) entries that had no phonetics at all
     using suffix derivation from already-curated base entries + explicit
     overrides for irregular / compound words.
   - Cleans PUA glyphs and stray leading dots. ASCII `g` is intentionally
     kept (see module note in the report) for consistent rendering.

4. Formatting & duplicate cleanup
   - Removes literal `\\r` from `en_definition` and normalizes bare WordNet
     POS prefixes (`n `, `v `, `s `, `a `, `r `) to `n. ` / `v. ` / `adj. ` /
     `adv. `.
   - Fixes residual traditional / variant Chinese (`藉口` -> `借口`,
     `藉慰` -> `慰藉`, `乌乾达` -> `乌干达`, `最後` -> `最后`); keeps
     `声名狼藉` and `乾坤`.
   - Merges duplicate `wifi` into `wi-fi` (keeps both examples, adds alias).
   - Unifies `no pain no gain` key/word to `no pain, no gain` and keeps a
     punctuation-free alias.
   - Bumps `meta.version` to `v5`; `schema_version` stays 4.
"""

from __future__ import annotations

import gzip
import os
import re
import sqlite3
import sys
import tempfile
from pathlib import Path

DICT_GZ = (
    Path(__file__).resolve().parent.parent
    / "assets"
    / "dictionary"
    / "offline_dict.sqlite.gz"
)

TARGET_VERSION = "v5"
SCHEMA_VERSION = "4"

# ---------------------------------------------------------------------------
# 1. Lemma redirects that shadow independent senses
# ---------------------------------------------------------------------------

# High-confidence homographs / lexicalized forms whose own entry carries a
# meaning not present in the redirected lemma entry.
LEMMA_SHADOWS_TO_DROP = (
    # Homographs with another base form
    "leaves",
    "lives",
    "axes",
    "bases",
    "analyses",
    "diagnoses",
    "prognoses",
    "staves",
    # Past participles / past tense with independent adjective or noun senses
    "abode",
    "known",
    "spent",
    "chose",
    "driven",
    "fallen",
    "blown",
    "said",
    "spun",
    "sunk",
    "wove",
    # Lexicalized gerunds / nouns / plurals
    "bleeding",
    "casing",
    "billing",
    "carpeting",
    "grounds",
    "looks",
    "spirits",
    "times",
    "troops",
    "pains",
    "ashes",
    "quarters",
    "depths",
    "compasses",
    "days",
    "nights",
    "mornings",
    "evenings",
    "afternoons",
    "seconds",
    "hands",
    "heads",
)

# Rewritten translations for homographs whose old translation was a bare
# "pl." / "X的复数" stub that hid the other base form.
SHADOW_TRANSLATION_OVERRIDES: dict[str, str] = {
    "leaves": "n. 树叶；花瓣（leaf 的复数）\nv. 离开；留下（leave 的第三人称单数）",
    "lives": "n. 生命；生活（life 的复数）\nv. 居住；生活（live 的第三人称单数）",
    "axes": "n. 斧头（ax 的复数）；轴，轴线（axis 的复数）",
    "bases": "n. 基础；基地（base 的复数）；基础；根据（basis 的复数）",
    "analyses": "n. 分析；检验（analysis 的复数）\nv. 分析（analyse 的第三人称单数）",
    "diagnoses": "n. 诊断；判断（diagnosis 的复数）\nv. 诊断（diagnose 的第三人称单数）",
    "prognoses": "n. 预后；预测（prognosis 的复数）",
    "staves": "n. 棍棒；法杖（stave 的复数）；工作人员（staff 的复数）",
}

# For entries that keep their translation, append a base-form line if the
# translation does not already mention the base form.
SHADOW_NOTE_APPENDS: dict[str, str] = {
    "bleeding": "bleed 的现在分词",
    "casing": "case 的现在分词",
    "billing": "bill 的现在分词",
    "carpeting": "carpet 的现在分词",
    "grounds": "ground 的复数",
    "looks": "look 的第三人称单数；look 的复数",
    "spirits": "spirit 的复数",
    "times": "time 的复数",
    "troops": "troop 的复数",
    "pains": "pain 的复数",
    "ashes": "ash 的复数",
    "quarters": "quarter 的复数",
    "depths": "depth 的复数",
    "compasses": "compass 的复数",
    "days": "day 的复数",
    "nights": "night 的复数",
    "mornings": "morning 的复数",
    "evenings": "evening 的复数",
    "afternoons": "afternoon 的复数",
    "seconds": "second 的复数",
    "hands": "hand 的复数",
    "heads": "head 的复数",
}

# Entries whose existing translation already carries the base-form note;
# verified after the mapping is dropped so nothing silently loses the note.
SHADOW_KEEP_AS_IS: dict[str, str] = {
    "abode": "abide",
    "known": "know",
    "spent": "spend",
    "chose": "choose",
    "driven": "drive",
    "fallen": "fall",
    "blown": "blow",
    "said": "say",
    "spun": "spin",
    "sunk": "sink",
    "wove": "weave",
}

# Wrong redirects found by cross-checking `exchange` 0: against `lemmas`.
LEMMA_RETARGETS: dict[str, str] = {
    "bathed": "bathe",
    "bussed": "buss",
    "feeding": "feed",
    "laded": "lade",
    "lades": "lade",
    "lading": "lade",
    "palled": "pall",
    "palling": "pall",
    "tinged": "tinge",
    "aches": "ache",
}

# ---------------------------------------------------------------------------
# 2. Broken / misleading core entries
# ---------------------------------------------------------------------------

CORE_ENTRY_TRANSLATIONS: dict[str, str] = {
    "accelerating": "adj. 加速的；促进的\nv. 加速（accelerate 的现在分词）",
    "affordable": "adj. 买得起的；负担得起的；价格合理的",
    "aquifer": "n. 含水层；蓄水层",
    "befuddlement": "n. 迷惘；困惑；迷糊",
    "brawling": "n. 吵架；喧闹；斗殴\nadj. 喧闹的",
    "compaction": "n. 压缩；压实；精简",
    "competitiveness": "n. 竞争力；竞争性",
    "conciseness": "n. 简洁；简明；精炼",
    "desalination": "n. 脱盐；海水淡化",
    "discography": "n. 唱片目录；唱片作品；椎间盘造影术",
    "discretionary": "adj. 自由裁量的；酌情决定的",
    "dissenting": "adj. 不同意的；持异议的\nv. 持异议（dissent 的现在分词）",
    "effluvia": "n. 臭气；排出物（effluvium 的复数）",
    "embryological": "adj. 胚胎学的",
    "expanding": "adj. 扩大的；扩张的；增长的\nv. 扩大（expand 的现在分词）",
    "extremist": "n. 极端主义者；过激分子\nadj. 极端的；过激的",
    "facilitation": "n. 促进；便利；助长",
    "factorable": "adj. 可因式分解的；可分解因子的",
    "flagella": "n. 鞭毛（flagellum 的复数）",
    "genome": "n. 基因组；染色体组",
    "glitch": "n. 小故障；小差错；失灵\nvi. 出现故障",
    "gusher": "n. 喷油井；自喷井；喷泉；滔滔不绝的人",
    "handedness": "n. 惯用手；利手；用手习惯",
    "hands-on": "adj. 亲自动手的；实践性的；实际操作的",
    "infliction": "n. 施加；处罚；痛苦",
    "interconnecting": "adj. 互连的；相互连接的\nv. 互连（interconnect 的现在分词）",
    "interdisciplinary": "adj. 跨学科的；交叉学科的",
    "layering": "n. 分层；分层法；压条\nv. 分层（layer 的现在分词）",
    "misrepresentation": "n. 虚假陈述；误传；歪曲",
    "orthodontics": "n. 口腔正畸学；牙齿矫正",
    "overlapping": "adj. 重叠的；覆盖的\nn. 重叠；覆盖",
    "overriding": "adj. 首要的；压倒一切的；优先的",
    "oversecretion": "n. 分泌过多",
    "potash": "n. 钾碱；碳酸钾；草木灰",
    "processing": "n. 处理；加工；处理过程\nv. 处理（process 的现在分词）",
    "prototypical": "adj. 原型的；典型的；有代表性的",
    "recurring": "adj. 反复的；经常性的；循环的；复发的",
    "reheating": "n. 再加热；重新加热",
    "reschedule": "v. 重新安排；改期；重新排定",
    "retool": "v. 重新装备；重组；调整",
    "revitalization": "n. 复兴；振兴；复苏",
    "shifting": "adj. 变化的；移动的；不断变化的\nn. 移位",
    "smelting": "n. 熔炼；冶炼",
    "supplicant": "n. 恳求者；哀求者\nadj. 恳求的",
    "unidimensional": "adj. 一维的；单维的；片面的",
    "uniqueness": "n. 唯一性；独特性",
    "unjustified": "adj. 不合理的；未经证实的；无根据的",
    "unsubstantiated": "adj. 未经证实的；无根据的",
    "mills": "n. 磨坊；工厂；轧钢机（mill 的复数）\nn. 米尔斯（姓氏）",
    "rivers": "n. 河流；江河（river 的复数）\nn. 里弗斯（姓氏）；河流州（尼日利亚州名）",
    "tours": "n. 旅行；旅游；巡回演出（tour 的复数）\nn. 图尔斯（姓氏）；图尔市（法国城市名）",
}

CORE_EN_DEFINITION_FIXES: dict[str, str] = {
    "mills": (
        "n. a building fitted with machinery for grinding grain into flour\n"
        "n. a factory or plant with machinery\n"
        "n. (Mills) a surname"
    ),
    "rivers": (
        "n. a large natural stream of water (larger than a creek)\n"
        "n. (Rivers) a surname; Rivers State in Nigeria"
    ),
    "tours": (
        "n. a journey or route through several places; plural of tour\n"
        "n. a city in western France on the Loire River"
    ),
    "affordable": "adj. that you have the financial means for",
    "prototypical": "adj. representing or constituting an original type after which other similar things are patterned",
    "unjustified": "adj. lacking justification or authorization",
    "unsubstantiated": "adj. unsupported by other evidence",
}

# New examples for entries that had none / only a name sense.
CORE_EXAMPLE_FIXES: dict[str, tuple[str, str]] = {
    "mills": (
        "The old mills along the river have been turned into museums.",
        "河边的老磨坊已被改造成博物馆。",
    ),
}

# ---------------------------------------------------------------------------
# 3. Phonetics
# ---------------------------------------------------------------------------

CURATED_PHONETICS: dict[str, tuple[str, str]] = {
    "genre": ("ˈʒɒnrə", "ˈʒɑːnrə"),
    "squirrel": ("ˈskwɪrəl", "ˈskwɜːrəl"),
    "colonel": ("ˈkɜːnəl", "ˈkɜːrnəl"),
    "affordable": ("əˈfɔːdəbl", "əˈfɔːrdəbl"),
    # Homographs whose entry now covers both base forms.
    "lives": ("laɪvz; lɪvz", "laɪvz; lɪvz"),
    "axes": ("ˈæksɪz; ˈæksiːz", "ˈæksɪz; ˈæksiːz"),
    "bases": ("ˈbeɪsɪz; ˈbeɪsiːz", "ˈbeɪsɪz; ˈbeɪsiːz"),
    "analyses": ("əˈnæləsiːz; ˈænəlaɪzɪz", "əˈnæləsiːz; ˈænəlaɪzɪz"),
    "diagnoses": ("ˌdaɪəɡˈnəʊsiːz; ˈdaɪəɡnəʊzɪz", "ˌdaɪəɡˈnoʊsiːz; ˈdaɪəɡnoʊzɪz"),
    "prognoses": ("prɒɡˈnəʊsiːz", "prɑːɡˈnoʊsiːz"),
    "grounds": ("graʊndz", "graʊndz"),
    "hands": ("hændz", "hændz"),
    "unsubstantiated": ("ˌʌnsəbˈstænʃieɪtɪd", "ˌʌnsəbˈstænʃieɪtɪd"),
}

# Short `i` -> `ɪ`, but keep `iː`, word-final /i/ and `i` before a vowel
# (including `i` + stress + vowel, as in abbreviation /əˌbriːviˈeɪʃən/).
_SHORT_I_RE = re.compile(
    r"i(?![ːaeiouæɑɒɔəɛɜɪʊʌ]|$|[ˈˌ][aeiouæɑɒɔəɛɜɪʊʌ]|[\s;,.()])"
)
_PUA_GLYPH_RE = re.compile(r"[\ue000-\uf8ff]")

_VOWELS = "aeiouæɑɒɔəɛɜɪʊʌ"
_SIBILANT_END = ("s", "z", "ʃ", "ʒ", "tʃ", "dʒ")
_VOICELESS_END = ("p", "t", "k", "f", "θ")

# Irregular / compound words that cannot be derived safely by suffix rules.
CURATED_MISSING_PHONETICS: dict[str, tuple[str, str]] = {
    "asymmetrical": ("ˌeɪsɪˈmetrɪkl", "ˌeɪsɪˈmetrɪkl"),
    "avocational": ("ˌævəʊˈkeɪʃənl", "ˌævoʊˈkeɪʃənl"),
    "baby-sitter": ("ˈbeɪbi ˌsɪtə(r)", "ˈbeɪbi ˌsɪtər"),
    "byline": ("ˈbaɪlaɪn", "ˈbaɪlaɪn"),
    "cardiologist": ("ˌkɑːdiˈɒlədʒɪst", "ˌkɑːrdiˈɑːlədʒɪst"),
    "cometary": ("ˈkɒmɪtəri", "ˈkɑːmɪteri"),
    "double-cross": ("ˌdʌbl ˈkrɒs", "ˌdʌbl ˈkrɔːs"),
    "down-to-earth": ("ˌdaʊn tu ˈɜːθ", "ˌdaʊn tu ˈɜːrθ"),
    "eclat": ("eɪˈklɑː", "eɪˈklɑː"),
    "even-tempered": ("ˌiːvn ˈtempəd", "ˌiːvn ˈtempərd"),
    "eye-catching": ("ˈaɪ kætʃɪŋ", "ˈaɪ kætʃɪŋ"),
    "facelift": ("ˈfeɪslɪft", "ˈfeɪslɪft"),
    "fail-safe": ("ˈfeɪl seɪf", "ˈfeɪl seɪf"),
    "far-reaching": ("ˌfɑː ˈriːtʃɪŋ", "ˌfɑːr ˈriːtʃɪŋ"),
    "flatulence": ("ˈflætʃələns", "ˈflætʃələns"),
    "four-poster": ("ˌfɔː ˈpəʊstə(r)", "ˌfɔːr ˈpoʊstər"),
    "freelancer": ("ˈfriːlɑːnsə(r)", "ˈfriːlænsər"),
    "full-blown": ("ˌfʊl ˈbləʊn", "ˌfʊl ˈbloʊn"),
    "full-bodied": ("ˌfʊl ˈbɒdid", "ˌfʊl ˈbɑːdid"),
    "hands-on": ("ˌhændz ˈɒn", "ˌhændz ˈɑːn"),
    "heavy-handedness": ("ˌhevi ˈhændɪdnəs", "ˌhevi ˈhændɪdnəs"),
    "herpetologist": ("ˌhɜːpəˈtɒlədʒɪst", "ˌhɜːrpəˈtɑːlədʒɪst"),
    "hyperactivity": ("ˌhaɪpərækˈtɪvəti", "ˌhaɪpərækˈtɪvəti"),
    "indispensability": ("ˌɪndɪˌspensəˈbɪləti", "ˌɪndɪˌspensəˈbɪləti"),
    "inextricably": ("ˌɪnɪkˈstrɪkəbli", "ˌɪnɪkˈstrɪkəbli"),
    "lackluster": ("ˈlæklʌstə(r)", "ˈlæklʌstər"),
    "larvae": ("ˈlɑːviː", "ˈlɑːrviː"),
    "long-range": ("ˌlɒŋ ˈreɪndʒ", "ˌlɔːŋ ˈreɪndʒ"),
    "multistory": ("ˌmʌltiˈstɔːri", "ˌmʌltiˈstɔːri"),
    "naysayer": ("ˈneɪˌseɪə(r)", "ˈneɪˌseɪər"),
    "off-key": ("ˌɒf ˈkiː", "ˌɔːf ˈkiː"),
    "offstage": ("ˌɒfˈsteɪdʒ", "ˌɔːfˈsteɪdʒ"),
    "patroller": ("pəˈtrəʊlə(r)", "pəˈtroʊlər"),
    "prototypical": ("ˌprəʊtəˈtɪpɪkl", "ˌproʊtəˈtɪpɪkl"),
    "recurring": ("rɪˈkɜːrɪŋ", "rɪˈkɜːrɪŋ"),
    "rentable": ("ˈrentəbl", "ˈrentəbl"),
    "ruins": ("ˈruːɪnz", "ˈruːɪnz"),
    "saltiness": ("ˈsɔːltinəs", "ˈsɔːltinəs"),
    "seamen": ("ˈsiːmən", "ˈsiːmən"),
    "shiftiness": ("ˈʃɪftinəs", "ˈʃɪftinəs"),
    "shoplift": ("ˈʃɒplɪft", "ˈʃɑːplɪft"),
    "spectra": ("ˈspektrə", "ˈspektrə"),
    "star-crossed": ("ˈstɑː krɒst", "ˈstɑːr krɔːst"),
    "stimuli": ("ˈstɪmjulaɪ", "ˈstɪmjulaɪ"),
    "stinginess": ("ˈstɪndʒinəs", "ˈstɪndʒinəs"),
    "subduct": ("səbˈdʌkt", "səbˈdʌkt"),
    "subjected": ("səbˈdʒektɪd", "səbˈdʒektɪd"),
    "thousand-fold": ("ˈθaʊznd fəʊld", "ˈθaʊznd foʊld"),
    "throes": ("θrəʊz", "θroʊz"),
    "tresses": ("ˈtresɪz", "ˈtresɪz"),
    "turnpike": ("ˈtɜːnpaɪk", "ˈtɜːrnpaɪk"),
    "unjustified": ("ˌʌnˈdʒʌstɪfaɪd", "ˌʌnˈdʒʌstɪfaɪd"),
    "unquestionably": ("ˌʌnˈkwestʃənəbli", "ˌʌnˈkwestʃənəbli"),
    "unregulated": ("ˌʌnˈregjuleɪtɪd", "ˌʌnˈregjuleɪtɪd"),
    "well-groomed": ("ˌwel ˈgruːmd", "ˌwel ˈgruːmd"),
}

# ---------------------------------------------------------------------------
# 4. Formatting & duplicate cleanup
# ---------------------------------------------------------------------------

ZH_REPLACEMENTS: tuple[tuple[str, str], ...] = (
    ("藉慰", "慰藉"),
    ("藉口", "借口"),
    ("乌乾达", "乌干达"),
    ("最後", "最后"),
)

_BARE_POS_RE = re.compile(r"(?m)^(n|v|s|a|r)\s+(?=\S)")
_BARE_POS_MAP = {"n": "n.", "v": "v.", "s": "adj.", "a": "adj.", "r": "adv."}


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


def _clean_ipa_chars(raw: str) -> str:
    s = raw.replace("（", "(").replace("）", ")")
    s = _PUA_GLYPH_RE.sub("ɪ", s)
    s = s.lstrip(". ")
    return s


def _normalize_short_i(raw: str) -> str:
    # ECDICT legacy `ɒi` / `ɒɪ` is always the CHOICE diphthong /ɔɪ/.
    fixed = raw.replace("ɒi", "ɔɪ").replace("ɒɪ", "ɔɪ")
    return _SHORT_I_RE.sub("ɪ", fixed)


def _normalize_en_definition(text: str) -> str:
    cleaned = text.replace("\\r", "")
    cleaned = _BARE_POS_RE.sub(lambda m: _BARE_POS_MAP[m.group(1)] + " ", cleaned)
    return cleaned


def _apply_suffix_rule(base_ipa: str, rule: str) -> str | None:
    if not base_ipa:
        return None
    ipa = base_ipa.strip()
    if rule == "plural":
        if ipa.endswith("(r)"):
            return ipa[:-3] + "z"
        if ipa.endswith(_SIBILANT_END):
            return ipa + "ɪz"
        if ipa.endswith(_VOICELESS_END):
            return ipa + "s"
        return ipa + "z"
    if rule == "ed":
        core = ipa[:-3] if ipa.endswith("(r)") else ipa
        if core.endswith(("t", "d")):
            return core + "ɪd"
        if core.endswith(("p", "k", "f", "θ", "s", "ʃ", "tʃ")):
            return core + "t"
        return core + "d"
    if rule == "ing":
        if ipa.endswith("(r)"):
            return ipa[:-3] + "rɪŋ"
        if ipa.endswith("ə"):
            return ipa + "rɪŋ"
        return ipa + "ɪŋ"
    if rule == "ly":
        if ipa.endswith("ənəl"):
            return ipa[:-2] + "əli"
        if ipa.endswith("kəl"):
            return ipa[:-2] + "li"
        if ipa.endswith("əl"):
            return ipa[:-2] + "li"
        if ipa.endswith("l"):
            return ipa + "i"
        return ipa + "li"
    if rule == "ness":
        return ipa + "nəs"
    if rule == "ment":
        return ipa + "mənt"
    if rule == "able":
        if ipa.endswith("(r)"):
            return ipa[:-3] + "rəbl"
        return ipa + "əbl"
    if rule == "er":
        if ipa.endswith("(r)"):
            return ipa[:-3] + "ərə(r)"
        if ipa.endswith("ə"):
            return ipa + "rə(r)"
        return ipa + "ə(r)"
    return None


def _derive_one(
    word: str,
    lookup: dict[str, tuple[str | None, str | None]],
) -> tuple[str, str] | None:
    """Derive (uk, us) for a missing core word from existing base entries."""
    if word in CURATED_MISSING_PHONETICS:
        return CURATED_MISSING_PHONETICS[word]

    def base_of(name: str) -> tuple[str, str] | None:
        row = lookup.get(name)
        if not row or not row[0]:
            return None
        uk = row[0]
        us = row[1] or row[0]
        return uk, us

    candidates: list[tuple[str, str]] = []
    # Regular suffix rules, ordered by specificity.
    if word.endswith("ified"):
        candidates.append((word[:-4] + "y", "ed"))
    if word.endswith("ied"):
        candidates.append((word[:-3] + "y", "ed"))
    if word.endswith("ed"):
        stem = word[:-2]
        candidates.extend([(stem, "ed"), (word[:-1], "ed")])
        if len(stem) >= 2 and stem[-1] == stem[-2]:
            candidates.append((stem[:-1], "ed"))
    if word.endswith("d") and not word.endswith("ed"):
        candidates.append((word[:-1], "ed"))
    if word.endswith("ing"):
        stem = word[:-3]
        candidates.extend([(stem, "ing"), (stem + "e", "ing")])
        if len(stem) >= 2 and stem[-1] == stem[-2]:
            candidates.append((stem[:-1], "ing"))
    if word.endswith("ness"):
        candidates.append((word[:-4], "ness"))
    if word.endswith("ment"):
        candidates.append((word[:-4], "ment"))
    if word.endswith("able"):
        candidates.append((word[:-4], "able"))
    if word.endswith("er"):
        stem = word[:-2]
        candidates.extend([(stem, "er"), (stem + "e", "er")])
        if len(stem) >= 2 and stem[-1] == stem[-2]:
            candidates.append((stem[:-1], "er"))
    if word.endswith("ly"):
        stem = word[:-2]
        candidates.extend(
            [
                (stem, "ly"),
                (stem + "e", "ly"),
                (stem + "al", "ly"),
                (stem + "ical", "ly"),
            ]
        )
    if word.endswith("ies"):
        candidates.append((word[:-3] + "y", "plural"))
    if word.endswith("es"):
        candidates.append((word[:-2], "plural"))
        candidates.append((word[:-1], "plural"))
    if word.endswith("s"):
        candidates.append((word[:-1], "plural"))

    seen: set[str] = set()
    for base, rule in candidates:
        if base in seen:
            continue
        seen.add(base)
        found = base_of(base)
        if not found:
            continue
        uk = _apply_suffix_rule(found[0], rule)
        us = _apply_suffix_rule(found[1], rule)
        if uk:
            return uk, us or uk

    # un- prefix: derive the remainder and prepend /ʌn/ when stress allows.
    if word.startswith("un") and len(word) > 4:
        rest = _derive_one(word[2:], lookup)
        if rest:
            return "ʌn" + rest[0].lstrip("ˈˌ"), "ʌn" + rest[1].lstrip("ˈˌ")
    return None


# ---------------------------------------------------------------------------
# Main transformation
# ---------------------------------------------------------------------------


def fix_database(gz_path: Path) -> dict[str, int]:
    if not gz_path.exists():
        raise FileNotFoundError(f"Dictionary not found: {gz_path}")

    stats: dict[str, int] = {
        "entries": 0,
        "core_translations_fixed": 0,
        "core_en_definitions_fixed": 0,
        "examples_added": 0,
        "en_def_cr_fixed": 0,
        "en_def_pos_fixed": 0,
        "zh_replacements": 0,
        "phonetic_curated": 0,
        "phonetic_short_i_fixed": 0,
        "phonetic_glyph_fixed": 0,
        "phonetic_missing_filled": 0,
        "phonetic_missing_unresolved": 0,
        "lemmas_shadow_dropped": 0,
        "lemmas_retargeted": 0,
        "shadow_notes_added": 0,
        "wifi_merged": 0,
        "no_pain_key_unified": 0,
    }

    with tempfile.TemporaryDirectory(prefix="fix_offline_dict_v5_") as tmpdir:
        db_path = Path(tmpdir) / "offline_dict.sqlite"
        with gzip.open(gz_path, "rb") as fin, open(db_path, "wb") as fout:
            fout.write(fin.read())

        conn = sqlite3.connect(str(db_path))
        conn.row_factory = sqlite3.Row
        try:
            cur = conn.cursor()
            version_row = cur.execute(
                "SELECT value FROM meta WHERE key = 'version'"
            ).fetchone()
            current_version = version_row[0] if version_row else None
            if current_version != "v4":
                raise RuntimeError(
                    f"fix_offline_dict_v5.py expects a v4 dictionary, got "
                    f"{current_version!r}; run build_offline_dict.py instead"
                )
            keys = {row[0] for row in cur.execute("SELECT key FROM entries")}
            stats["entries"] = len(keys)

            # -- 4a. Chinese replacements in all Chinese-bearing columns -----
            for table, columns, id_col in (
                ("entries", ("translation", "example_zh"), "key"),
                ("examples", ("zh",), "id"),
            ):
                for col in columns:
                    rows = cur.execute(
                        f"SELECT {id_col}, {col} FROM {table} WHERE {col} IS NOT NULL"
                    ).fetchall()
                    updates = []
                    for row_id, text in rows:
                        new_text = text
                        for old, new in ZH_REPLACEMENTS:
                            new_text = new_text.replace(old, new)
                        if new_text != text:
                            updates.append((new_text, row_id))
                    if updates:
                        cur.executemany(
                            f"UPDATE {table} SET {col} = ? WHERE {id_col} = ?",
                            updates,
                        )
                        stats["zh_replacements"] += len(updates)

            # -- 4b. en_definition literal \r + bare POS prefix --------------
            en_rows = cur.execute(
                "SELECT key, en_definition FROM entries "
                "WHERE en_definition IS NOT NULL AND TRIM(en_definition) != ''"
            ).fetchall()
            en_updates = []
            for row in en_rows:
                old = row["en_definition"]
                new = _normalize_en_definition(old)
                if new != old:
                    en_updates.append((new, row["key"]))
                    if "\\r" in old or "\r" in old:
                        stats["en_def_cr_fixed"] += 1
                    if _BARE_POS_RE.search(old):
                        stats["en_def_pos_fixed"] += 1
            if en_updates:
                cur.executemany(
                    "UPDATE entries SET en_definition = ? WHERE key = ?", en_updates
                )

            # -- 2. Curated core entry fixes --------------------------------
            for key, translation in CORE_ENTRY_TRANSLATIONS.items():
                if key not in keys:
                    raise AssertionError(f"curated core entry missing: {key}")
                cur.execute(
                    "UPDATE entries SET translation = ? WHERE key = ?",
                    (translation, key),
                )
                stats["core_translations_fixed"] += 1

            for key, en_def in CORE_EN_DEFINITION_FIXES.items():
                if key not in keys:
                    raise AssertionError(f"curated en_definition entry missing: {key}")
                cur.execute(
                    "UPDATE entries SET en_definition = ? WHERE key = ?", (en_def, key)
                )
                stats["core_en_definitions_fixed"] += 1

            for key, (example_en, example_zh) in CORE_EXAMPLE_FIXES.items():
                if key not in keys:
                    raise AssertionError(f"curated example entry missing: {key}")
                cur.execute(
                    "UPDATE entries SET example = ?, example_zh = ? WHERE key = ?",
                    (example_en, example_zh, key),
                )
                cur.execute("DELETE FROM examples WHERE entry_key = ?", (key,))
                next_id = (
                    cur.execute("SELECT COALESCE(MAX(id), 0) + 1 FROM examples").fetchone()[0]
                )
                cur.execute(
                    "INSERT INTO examples (id, entry_key, pos, sense, en, zh, source, sort_order) "
                    "VALUES (?, ?, NULL, NULL, ?, ?, 'curated', 0)",
                    (next_id, key, example_en, example_zh),
                )
                stats["examples_added"] += 1

            # -- 3a. Curated phonetics --------------------------------------
            for key, (uk, us) in CURATED_PHONETICS.items():
                if key not in keys:
                    raise AssertionError(f"curated phonetic entry missing: {key}")
                if us == uk:
                    us = None
                cur.execute(
                    "UPDATE entries SET phonetic = ?, phonetic_uk = ?, phonetic_us = ? "
                    "WHERE key = ?",
                    (uk, uk, us, key),
                )
                stats["phonetic_curated"] += 1

            # -- 3b. Normalize all phonetics (PUA glyphs, short i -> ɪ) -----
            ph_rows = cur.execute(
                "SELECT key, phonetic, phonetic_uk, phonetic_us FROM entries"
            ).fetchall()
            ph_updates = []
            for row in ph_rows:
                old_ph, old_uk, old_us = row["phonetic"], row["phonetic_uk"], row["phonetic_us"]
                new_ph = _normalize_short_i(_clean_ipa_chars(old_ph)) if old_ph else old_ph
                new_uk = _normalize_short_i(_clean_ipa_chars(old_uk)) if old_uk else old_uk
                new_us = _normalize_short_i(_clean_ipa_chars(old_us)) if old_us else old_us
                if (new_ph, new_uk, new_us) != (old_ph, old_uk, old_us):
                    ph_updates.append((new_ph, new_uk, new_us, row["key"]))
                    if any(
                        v and _PUA_GLYPH_RE.search(v)
                        for v in (old_ph, old_uk, old_us)
                    ):
                        stats["phonetic_glyph_fixed"] += 1
                    if any(
                        v and _SHORT_I_RE.search(v) for v in (old_ph, old_uk, old_us)
                    ):
                        stats["phonetic_short_i_fixed"] += 1
            if ph_updates:
                cur.executemany(
                    "UPDATE entries SET phonetic = ?, phonetic_uk = ?, phonetic_us = ? "
                    "WHERE key = ?",
                    ph_updates,
                )

            # -- 3c. Backfill missing core phonetics ------------------------
            lookup = {
                row["key"]: (row["phonetic_uk"], row["phonetic_us"])
                for row in cur.execute(
                    "SELECT key, phonetic_uk, phonetic_us FROM entries"
                )
            }
            missing = [
                row[0]
                for row in cur.execute(
                    "SELECT key FROM entries "
                    "WHERE (phonetic_uk IS NULL OR TRIM(phonetic_uk) = '') "
                    "AND (oxford = 1 OR (tags IS NOT NULL AND TRIM(tags) != '')) "
                    "ORDER BY key"
                )
            ]
            unresolved: list[str] = []
            for key in missing:
                derived = _derive_one(key, lookup)
                if not derived:
                    unresolved.append(key)
                    continue
                uk, us = derived
                uk = _normalize_short_i(_clean_ipa_chars(uk))
                us = _normalize_short_i(_clean_ipa_chars(us))
                if us == uk:
                    us = None
                cur.execute(
                    "UPDATE entries SET phonetic = ?, phonetic_uk = ?, phonetic_us = ? "
                    "WHERE key = ?",
                    (uk, uk, us, key),
                )
                stats["phonetic_missing_filled"] += 1
            stats["phonetic_missing_unresolved"] = len(unresolved)
            if unresolved:
                raise AssertionError(f"unresolved missing phonetics: {unresolved}")

            # -- 4c. Merge wifi into wi-fi ----------------------------------
            if "wifi" in keys and "wi-fi" in keys:
                # Keep the existing wi-fi example as #0 and append wifi's.
                cur.execute(
                    "UPDATE examples SET entry_key = 'wi-fi', sort_order = 1 "
                    "WHERE entry_key = 'wifi'"
                )
                cur.execute("DELETE FROM entries WHERE key = 'wifi'")
                cur.execute(
                    "INSERT OR REPLACE INTO lemmas (inflected, lemma) VALUES ('wifi', 'wi-fi')"
                )
                stats["wifi_merged"] = 1

            # -- 4d. Unify no pain no gain key/word -------------------------
            if "no pain no gain" in keys:
                if "no pain, no gain" in keys:
                    raise AssertionError("no pain, no gain already exists")
                cur.execute(
                    "UPDATE entries SET key = 'no pain, no gain', word = 'no pain, no gain' "
                    "WHERE key = 'no pain no gain'"
                )
                cur.execute(
                    "UPDATE examples SET entry_key = 'no pain, no gain' "
                    "WHERE entry_key = 'no pain no gain'"
                )
                cur.execute(
                    "INSERT OR REPLACE INTO lemmas (inflected, lemma) "
                    "VALUES ('no pain no gain', 'no pain, no gain')"
                )
                stats["no_pain_key_unified"] = 1

            # -- 1. Lemma shadow cleanup ------------------------------------
            for word in LEMMA_SHADOWS_TO_DROP:
                cur.execute("DELETE FROM lemmas WHERE inflected = ?", (word,))
                stats["lemmas_shadow_dropped"] += cur.rowcount

            for word, lemma in LEMMA_RETARGETS.items():
                if lemma not in keys:
                    raise AssertionError(f"retarget lemma missing: {lemma}")
                cur.execute(
                    "INSERT OR REPLACE INTO lemmas (inflected, lemma) VALUES (?, ?)",
                    (word, lemma),
                )
                stats["lemmas_retargeted"] += 1

            for word, translation in SHADOW_TRANSLATION_OVERRIDES.items():
                cur.execute(
                    "UPDATE entries SET translation = ? WHERE key = ?",
                    (translation, word),
                )

            for word, note in SHADOW_NOTE_APPENDS.items():
                row = cur.execute(
                    "SELECT translation FROM entries WHERE key = ?", (word,)
                ).fetchone()
                if row is None:
                    raise AssertionError(f"shadow entry missing: {word}")
                translation = row["translation"]
                base = note.split(" ")[0]
                if base not in translation:
                    cur.execute(
                        "UPDATE entries SET translation = ? WHERE key = ?",
                        (translation + "\n" + note, word),
                    )
                    stats["shadow_notes_added"] += 1

            # Sanity: kept shadow entries must still mention their base form.
            for word, base in SHADOW_KEEP_AS_IS.items():
                row = cur.execute(
                    "SELECT translation FROM entries WHERE key = ?", (word,)
                ).fetchone()
                if row is None:
                    raise AssertionError(f"shadow entry missing: {word}")
                if base not in row["translation"]:
                    raise AssertionError(f"shadow entry {word} lacks base note")

            # Defensive cleanup: dangling / self-referencing lemma rows.
            cur.execute(
                "DELETE FROM lemmas WHERE inflected = lemma OR lemma NOT IN "
                "(SELECT key FROM entries)"
            )

            # -- 5. Meta + integrity ---------------------------------------
            entry_count = cur.execute("SELECT COUNT(*) FROM entries").fetchone()[0]
            lemma_count = cur.execute("SELECT COUNT(*) FROM lemmas").fetchone()[0]
            example_count = cur.execute("SELECT COUNT(*) FROM examples").fetchone()[0]
            dual_count = cur.execute(
                "SELECT COUNT(*) FROM entries WHERE phonetic_uk IS NOT NULL "
                "AND phonetic_us IS NOT NULL AND phonetic_uk != phonetic_us"
            ).fetchone()[0]
            multi_example_count = cur.execute(
                "SELECT COUNT(*) FROM (SELECT entry_key FROM examples "
                "GROUP BY entry_key HAVING COUNT(*) > 1)"
            ).fetchone()[0]

            meta_updates = {
                "version": TARGET_VERSION,
                "schema_version": SCHEMA_VERSION,
                "entry_count": str(entry_count),
                "lemma_count": str(lemma_count),
                "example_count": str(example_count),
                "dual_phonetic_count": str(dual_count),
                "multi_example_entry_count": str(multi_example_count),
                "sources": "ECDICT (MIT) + Tatoeba (CC-BY 2.0 FR) + Curated v2-v5",
            }
            cur.executemany(
                "INSERT OR REPLACE INTO meta (key, value) VALUES (?, ?)",
                list(meta_updates.items()),
            )

            conn.commit()
            cur.execute("VACUUM")
            conn.commit()

            check = [row[0] for row in cur.execute("PRAGMA integrity_check").fetchall()]
            assert check == ["ok"], f"integrity check failed: {check}"
            quick = [row[0] for row in cur.execute("PRAGMA quick_check").fetchall()]
            assert quick == ["ok"], f"quick_check failed: {quick}"
        finally:
            conn.close()

        # Deterministic gzip (level 9, mtime=0), matching earlier scripts.
        # Write the temp archive next to the target so os.replace stays on
        # the same drive (Windows cannot rename across drives).
        tmp_out = gz_path.with_name(gz_path.name + ".tmp")
        try:
            with open(db_path, "rb") as f_in, open(tmp_out, "wb") as f_raw:
                with gzip.GzipFile(
                    filename="", mode="wb", compresslevel=9, mtime=0, fileobj=f_raw
                ) as f_gz:
                    f_gz.write(f_in.read())
            stats["raw_bytes"] = db_path.stat().st_size
            stats["gz_bytes"] = tmp_out.stat().st_size
            os.replace(tmp_out, gz_path)
        finally:
            if tmp_out.exists():
                tmp_out.unlink()

    return stats


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    result = fix_database(DICT_GZ)
    print("=== v5 P0 Fix Complete ===")
    for key, value in result.items():
        print(f"  {key}: {value}")
