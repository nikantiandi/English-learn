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


if __name__ == "__main__":
    unittest.main()
