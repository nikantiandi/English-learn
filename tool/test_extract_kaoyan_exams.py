import tempfile
import unittest
from pathlib import Path

import extract_kaoyan_exams as extractor


class ExtractKaoyanExamsTests(unittest.TestCase):
    def test_parse_answer_key_page_extracts_all_45_answers(self):
        sample = """
2024 年全国硕士研究生招生考试
英语一答案速查
Section I Use of English
题号 1 2 3 4 5 6 7 8 9 10
答案 A B C D A B C D A B
题号 11 12 13 14 15 16 17 18 19 20
答案 C D A B C D A B C D
Text 1
题号 21 22 23 24 25
答案 A B C D A
Text 2
题号 26 27 28 29 30
答案 B C D A B
Text 3
题号 31 32 33 34 35
答案 C D A B C
Text 4
题号 36 37 38 39 40
答案 D A B C D
Part B
题号 41 42 43 44 45
答案 E C F G B
"""
        parsed = extractor.parse_answer_key_page(sample)
        self.assertIsNotNone(parsed)
        year, answers = parsed
        self.assertEqual(year, 2024)
        self.assertEqual(len(answers), 45)
        self.assertEqual(answers[1], "A")
        self.assertEqual(answers[20], "D")
        self.assertEqual(answers[45], "B")

    def test_parse_answer_key_page_handles_true_false_2010_english2(self):
        sample = """
2010 年全国硕士研究生招生考试
英语二答案速查
Section I Use of English
题号 1 2 3 4 5 6 7 8 9 10
答案 D C B A A B D C B A
题号 11 12 13 14 15 16 17 18 19 20
答案 C D D A C B D C A B
Text 1
题号 21 22 23 24 25
答案 D A B C C
Text 2
题号 26 27 28 29 30
答案 A C B D B
Text 3
题号 31 32 33 34 35
答案 A A D C B
Text 4
题号 36 37 38 39 40
答案 D A C B D
Part B
题号 41 42 43 44 45
答案 F T F T F
"""
        parsed = extractor.parse_answer_key_page(sample)
        self.assertIsNotNone(parsed)
        year, answers = parsed
        self.assertEqual(year, 2010)
        self.assertEqual([answers[i] for i in range(41, 46)], ["F", "T", "F", "T", "F"])

    def test_normalize_cloze_blanks_replaces_markers_without_touching_years(self):
        raw = (
            "In 2009, this is _1_ important and __2__ useful. "
            "Also 3 between 1990 and 2024, it [4] works, and finally (5) ends "
            "while 6 shows up."
        )
        normalized = extractor.normalize_cloze_blanks(raw, expected_numbers=list(range(1, 7)))
        for n in range(1, 7):
            self.assertIn(f"[[{n}]]", normalized)
        self.assertIn("2009", normalized)
        self.assertIn("1990", normalized)
        self.assertIn("2024", normalized)

    def test_detect_part_b_subtype(self):
        self.assertEqual(
            extractor.detect_part_b_subtype(
                "The following paragraphs are given in a wrong order.",
                ["B", "F", "D", "G", "A"],
            ),
            "paragraphOrdering",
        )
        self.assertEqual(
            extractor.detect_part_b_subtype(
                "In the following text, some sentences have been removed.",
                ["C", "D", "A", "F", "G"],
            ),
            "gapFilling",
        )
        self.assertEqual(
            extractor.detect_part_b_subtype(
                "choosing the most suitable subheading from the list A-G",
                ["C", "E", "G", "B", "A"],
            ),
            "headingMatching",
        )
        self.assertEqual(
            extractor.detect_part_b_subtype(
                "match each of the numbered items in the left column to its corresponding information",
                ["D", "C", "E", "A", "B"],
            ),
            "informationMatching",
        )
        self.assertEqual(
            extractor.detect_part_b_subtype(
                "decide whether each of the statements is true or false.",
                ["F", "T", "F", "T", "F"],
            ),
            "trueFalse",
        )

    def test_apply_override_merges_unit_fields_deterministically(self):
        paper = {
            "paperId": "english1_2021",
            "units": [
                {
                    "unitId": "cloze",
                    "sectionKind": "cloze",
                    "paragraphs": ["old text"],
                    "questions": [{"number": 1, "stem": "", "options": []}],
                }
            ],
        }
        override = {
            "units": {
                "cloze": {
                    "paragraphs": ["fixed [[1]] text"],
                    "questions": [
                        {
                            "number": 1,
                            "stem": "",
                            "options": [
                                {"label": "A", "text": "peaks"},
                                {"label": "B", "text": "returns"},
                                {"label": "C", "text": "pauses"},
                                {"label": "D", "text": "fades"},
                            ],
                            "correctOption": "C",
                            "points": 0.5,
                        }
                    ],
                }
            }
        }
        merged = extractor.apply_override(paper, override)
        self.assertEqual(merged["units"][0]["paragraphs"], ["fixed [[1]] text"])
        self.assertEqual(merged["units"][0]["questions"][0]["correctOption"], "C")

    def test_validate_paper_catches_missing_blanks_options_and_bad_answers(self):
        valid = self._build_valid_paper()
        self.assertEqual(extractor.validate_paper(valid), [])

        broken = self._build_valid_paper()
        # Break cloze blank [[20]], remove one reading option, invalid Part B answer
        broken["units"][0]["paragraphs"] = [" ".join(f"[[{i}]]" for i in range(1, 20))]
        broken["units"][1]["questions"][0]["options"].pop()
        broken["units"][5]["questions"][0]["correctOption"] = "Z"
        errors = extractor.validate_paper(broken)
        self.assertTrue(any("[[20]]" in e for e in errors))
        self.assertTrue(any("21" in e for e in errors))
        self.assertTrue(any("41" in e for e in errors))

    def test_parse_writing_units_strips_chart_data_from_prompt(self):
        raw = """Section III Writing
Part A
51. Directions:
Write an email. (10 points)+
Part B
52. Directions:
Write an essay based on the charts below. In your essay, you should
1) describe the charts briefly,
2) interpret the charts, and
3) give your comments.
Write your answer in 160-200 words on the ANSWER SHEET. (20 points)
46.30% 27.9% 不接受 39.3% 完全接受
一项关于养老机器人的消费者接受度和首要关注点的调查
"""
        unit_a, unit_b = extractor.parse_writing_units(
            raw, "english1", 2026, "assets/practice/kaoyan/images/english1_2026_writing_b.png", "结构化图表说明"
        )
        self.assertTrue(unit_a["subjectiveItems"][0]["promptText"].endswith("(10 points)"))
        wb_prompt = unit_b["subjectiveItems"][0]["promptText"]
        self.assertTrue(wb_prompt.endswith("(20 points)"))
        self.assertNotIn("46.30%", wb_prompt)
        self.assertNotIn("养老机器人", wb_prompt)
        self.assertEqual(unit_b["paragraphs"], [wb_prompt])
        self.assertEqual(unit_b["subjectiveItems"][0]["visualContext"], "结构化图表说明")

    def test_strip_page_chrome_removes_watermarks_and_year_footers(self):
        raw = (
            "Hello world. 公众号：[ 弦姐考研 ] 持续免费分享各种考研干货\n"
            "Next line 2022年英语（二）试题第11 页共14 页\n"
            "Final line 英语(一)诚题 . 9.(共 14 页)"
        )
        cleaned = extractor.strip_page_chrome(raw)
        self.assertNotIn("公众号", cleaned)
        self.assertNotIn("共14 页", cleaned)
        self.assertNotIn("共 14 页", cleaned)
        self.assertIn("Hello world.", cleaned)

    def test_parse_part_b_heading_matching_separates_option_g_from_intro(self):
        raw = """Part B
Directions:
Read the following text and answer the questions by choosing the most suitable subheading from the list A-G for each numbered paragraph (41-45). Mark your answers on the ANSWER SHEET. (10 points)
[A] First heading
[B] Second heading
[C] Third heading
[D] Fourth heading
[E] Fifth heading
[F] Sixth heading
[G] Seventh heading
Article Title Here
Intro paragraph explaining the topic before numbered items.
41.___________________________
Paragraph forty-one body text.
42.___________________________
Paragraph forty-two body text.
43.___________________________
Paragraph forty-three body text.
44.___________________________
Paragraph forty-four body text.
45.___________________________
Paragraph forty-five body text.
"""
        answers = {41: "A", 42: "B", 43: "C", 44: "D", 45: "E"}
        parsed = extractor.parse_part_b(raw, answers)
        self.assertEqual(parsed["partBSubtype"], "headingMatching")
        opt_g = next(o for o in parsed["optionPool"] if o["label"] == "G")
        self.assertEqual(opt_g["text"], "Seventh heading")
        self.assertTrue(any("Article Title Here" in p for p in parsed["paragraphs"]))
        self.assertEqual(parsed["questions"][0]["stem"], "Paragraph forty-one body text.")

    def test_validate_paper_catches_content_hygiene_violations(self):
        dirty = self._build_valid_paper()
        dirty["units"][8]["subjectiveItems"][0]["promptText"] = "52. Directions: Write an essay. (20 points) 46.30% 安全"
        dirty["units"][1]["paragraphs"][0] = "This has con皿on OCR noise and 公众号:[ 弦姐考研 ] watermark."
        dirty["units"][1]["questions"][0]["options"][3]["text"] = "impulsive 33. Next stem [A] a [B] b"
        dirty["units"][5]["optionPool"][6]["text"] = "x" * 700
        errors = extractor.validate_paper(dirty)
        self.assertTrue(any("chart/CJK" in e for e in errors))
        self.assertTrue(any("watermark" in e for e in errors))
        self.assertTrue(any("CJK-in-English" in e for e in errors))
        self.assertTrue(any("bleeds into next question" in e for e in errors))
        self.assertTrue(any("abnormally long" in e for e in errors))

    def _build_valid_paper(self) -> dict:
        cloze_para = " ".join(f"word [[{i}]]" for i in range(1, 21))
        cloze_qs = [
            {
                "number": i,
                "stem": "",
                "options": [{"label": l, "text": f"opt{l}"} for l in "ABCD"],
                "correctOption": "A",
                "points": 0.5,
            }
            for i in range(1, 21)
        ]
        units = [
            {
                "unitId": "cloze",
                "sectionKind": "cloze",
                "title": "Section I Use of English",
                "directions": "Directions",
                "paragraphs": [cloze_para],
                "questions": cloze_qs,
            }
        ]
        for idx in range(4):
            start = 21 + idx * 5
            units.append(
                {
                    "unitId": f"reading_{idx + 1}",
                    "sectionKind": "reading",
                    "title": f"Text {idx + 1}",
                    "directions": "Directions",
                    "paragraphs": [
                        f"Paragraph for Text {idx + 1}. This passage contains enough academic discussion sentences to pass the minimum length quality gate cleanly."
                    ],
                    "questions": [
                        {
                            "number": qn,
                            "stem": f"Question {qn}?",
                            "options": [{"label": l, "text": f"choice {l}"} for l in "ABCD"],
                            "correctOption": "B",
                            "points": 2.0,
                        }
                        for qn in range(start, start + 5)
                    ],
                }
            )
        units.append(
            {
                "unitId": "part_b",
                "sectionKind": "partB",
                "title": "Part B",
                "directions": "Directions",
                "paragraphs": ["Part B text [[41]] [[42]] [[43]] [[44]] [[45]]"],
                "partBSubtype": "gapFilling",
                "optionPool": [{"label": l, "text": f"Option {l}"} for l in "ABCDEFG"],
                "questions": [
                    {
                        "number": qn,
                        "stem": f"Blank {qn}",
                        "options": [],
                        "correctOption": "A",
                        "points": 2.0,
                    }
                    for qn in range(41, 46)
                ],
            }
        )
        units.append(
            {
                "unitId": "translation",
                "sectionKind": "translation",
                "title": "Part C Translation",
                "directions": "Translate",
                "paragraphs": ["Context (46) s1 (47) s2 (48) s3 (49) s4 (50) s5."],
                "subjectiveItems": [
                    {
                        "number": n,
                        "promptText": f"Sentence {n}",
                        "wordTargetMin": None,
                        "wordTargetMax": None,
                        "imageAssetPath": None,
                        "visualContext": None,
                        "maxScore": 2.0,
                    }
                    for n in range(46, 51)
                ],
            }
        )
        units.append(
            {
                "unitId": "writing_a",
                "sectionKind": "writingA",
                "title": "Writing Part A",
                "directions": "Write an email",
                "paragraphs": [],
                "subjectiveItems": [
                    {
                        "number": 51,
                        "promptText": "Write an email.",
                        "wordTargetMin": 100,
                        "wordTargetMax": 120,
                        "imageAssetPath": None,
                        "visualContext": None,
                        "maxScore": 10.0,
                    }
                ],
            }
        )
        units.append(
            {
                "unitId": "writing_b",
                "sectionKind": "writingB",
                "title": "Writing Part B",
                "directions": "Write an essay",
                "paragraphs": [],
                "subjectiveItems": [
                    {
                        "number": 52,
                        "promptText": "Write an essay.",
                        "wordTargetMin": 160,
                        "wordTargetMax": 200,
                        "imageAssetPath": None,
                        "visualContext": None,
                        "maxScore": 20.0,
                    }
                ],
            }
        )
        return {
            "schemaVersion": 1,
            "paperId": "english1_2024",
            "examType": "english1",
            "year": 2024,
            "title": "2024 年考研英语一真题",
            "sourceQuality": "digital",
            "units": units,
        }

    def test_normalize_cloze_blanks_skips_prose_numbers_and_respects_order(self):
        raw = (
            "On June 11, 2009, around 12,000 people were tested. "
            "Children as young as 14 months can differentiate [13] good and bad. "
            "Sixty toddlers were each 14 to an adult tester, and 20 percent smiled. "
            "Each subject looked [15]. "
        )
        out = extractor.normalize_cloze_blanks(raw, expected_numbers=[13, 14, 15])
        self.assertIn("June 11, 2009", out)
        self.assertIn("12,000 people", out)
        self.assertIn("14 months", out)
        self.assertIn("[[13]]", out)
        self.assertIn("each [[14]] to an adult", out)
        self.assertIn("20 percent", out)
        self.assertIn("[[15]]", out)

    def test_validate_paper_rejects_out_of_order_or_duplicate_cloze_blanks(self):
        paper = self._build_valid_paper()
        paper["units"][0]["paragraphs"] = [
            " ".join(f"word [[{n}]]" for n in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 14, 13, 15, 16, 17, 18, 19, 20])
        ]
        errors = extractor.validate_paper(paper)
        self.assertTrue(any("unique 1..20 in order" in e for e in errors), errors)


if __name__ == "__main__":
    unittest.main()
