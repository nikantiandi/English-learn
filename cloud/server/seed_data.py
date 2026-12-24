from __future__ import annotations

from typing import Any

SAMPLE_ARTICLE_ID = "sample-science-sleep"

SAMPLE_ARTICLE_TITLE = "What Sleep Builds in the Brain"

SAMPLE_ARTICLE_CONTENT = """Sleep may look like an absence of activity, but the brain remains highly productive while we rest. Across the night, neural networks replay patterns they encountered during the day. This process is thought to strengthen important memories, connect new information with existing knowledge, and discard details that are unlikely to be useful.

Different stages of sleep appear to support different functions. Deep sleep is associated with the restoration of physical capacity and the consolidation of factual knowledge. REM sleep, during which dreaming is common, contributes to emotional processing and creative association. The stages alternate in cycles, which is why a shortened night can affect more than one aspect of cognition.

The practical implications are easy to underestimate. Students who sacrifice sleep to revisit notes may remember individual facts but struggle to see how those facts fit together. Professionals facing a difficult decision may benefit from stepping away rather than continuing to analyze the same evidence late into the evening.

Healthy sleep is not a single behavior but a set of conditions: regular timing, darkness, moderate temperature, and a period of winding down before bed. No supplement can fully replace those conditions. Understanding what the brain accomplishes during sleep makes the choice to protect it less abstract. Rest is not the opposite of learning; it is part of the work."""


def build_sample_article_for_user(now_iso: str) -> dict[str, Any]:
    word_count = len(SAMPLE_ARTICLE_CONTENT.split())
    return {
        "id": SAMPLE_ARTICLE_ID,
        "title": SAMPLE_ARTICLE_TITLE,
        "content": SAMPLE_ARTICLE_CONTENT,
        "sourceType": "sample",
        "sourceName": "English Learn Sample",
        "author": "English Learn Editorial",
        "publishedAt": "2026-01-01",
        "summary": "Why sleep is not the opposite of learning, but an essential stage where the brain consolidates memory and connects ideas.",
        "siteName": "English Learn",
        "wordCount": word_count,
        "difficulty": "CET-6 / Medium",
        "folder": "精选示例",
        "tags": "sample,science,sleep",
        "createdAt": now_iso,
        "updatedAt": now_iso,
        "deletedAt": None,
    }
