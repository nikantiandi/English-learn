import 'dart:convert';
import 'dart:typed_data';

import 'attempt_state.dart';
import 'models.dart';

class GradedQuestionOutcome {
  const GradedQuestionOutcome({
    required this.questionKey,
    required this.unitId,
    required this.questionNumber,
    required this.selectedOption,
    required this.correctOption,
    required this.isCorrect,
    required this.earnedPoints,
    required this.maxPoints,
  });

  final String questionKey;
  final String unitId;
  final int questionNumber;
  final String selectedOption;
  final String correctOption;
  final bool isCorrect;
  final double earnedPoints;
  final double maxPoints;
}

class ObjectiveGradeResult {
  const ObjectiveGradeResult({
    required this.earnedScore,
    required this.maxScore,
    required this.correctCount,
    required this.totalCount,
    required this.outcomes,
  });

  final double earnedScore;
  final double maxScore;
  final int correctCount;
  final int totalCount;
  final List<GradedQuestionOutcome> outcomes;
}

String normalizeAnswerOption(String raw) {
  final upper = raw.trim().toUpperCase();
  if (upper.length != 1) return '';
  const valid = {'A', 'B', 'C', 'D', 'E', 'F', 'G', 'T'};
  return valid.contains(upper) ? upper : '';
}

double roundToHalfPoint(double value) {
  return (value * 2).round() / 2.0;
}

double clampSubjectiveScore(double score, double maxScore) {
  final clamped = score.clamp(0.0, maxScore);
  return roundToHalfPoint(clamped).clamp(0.0, maxScore);
}

int countEnglishWords(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return 0;
  return trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
}

int countChineseChars(String text) {
  return RegExp(r'[\u4e00-\u9fff]').allMatches(text).length;
}

ObjectiveGradeResult gradeObjectiveQuestions({
  required String paperId,
  required List<({String unitId, ObjectiveQuestion question})> questions,
  required Map<String, String> answersByQuestionKey,
}) {
  var earned = 0.0;
  var max = 0.0;
  var correctCount = 0;
  final outcomes = <GradedQuestionOutcome>[];

  for (final item in questions) {
    final q = item.question;
    final key = buildQuestionKey(paperId, q.number);
    final selected = normalizeAnswerOption(answersByQuestionKey[key] ?? '');
    final expected = normalizeAnswerOption(q.correctOption);
    final ok = selected.isNotEmpty && selected == expected;
    final points = ok ? q.points : 0.0;
    earned += points;
    max += q.points;
    if (ok) correctCount += 1;
    outcomes.add(
      GradedQuestionOutcome(
        questionKey: key,
        unitId: item.unitId,
        questionNumber: q.number,
        selectedOption: selected,
        correctOption: expected,
        isCorrect: ok,
        earnedPoints: points,
        maxPoints: q.points,
      ),
    );
  }

  return ObjectiveGradeResult(
    earnedScore: earned,
    maxScore: max,
    correctCount: correctCount,
    totalCount: questions.length,
    outcomes: List<GradedQuestionOutcome>.unmodifiable(outcomes),
  );
}

double computeSubjectiveTotal(Iterable<double?> awardedScores) {
  var total = 0.0;
  for (final s in awardedScores) {
    if (s != null) total += s;
  }
  return total;
}

List<SectionAccuracyStat> computeSectionStats(
  Iterable<({SectionKind sectionKind, bool isCorrect})> outcomes,
) {
  final totals = <SectionKind, int>{};
  final corrects = <SectionKind, int>{};
  for (final o in outcomes) {
    if (!o.sectionKind.isObjective) continue;
    totals[o.sectionKind] = (totals[o.sectionKind] ?? 0) + 1;
    if (o.isCorrect) {
      corrects[o.sectionKind] = (corrects[o.sectionKind] ?? 0) + 1;
    }
  }
  return [
    for (final kind in const [
      SectionKind.cloze,
      SectionKind.reading,
      SectionKind.partB,
    ])
      SectionAccuracyStat(
        sectionKind: kind,
        totalAnswered: totals[kind] ?? 0,
        correctCount: corrects[kind] ?? 0,
      ),
  ];
}

int _rotr32(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

/// 计算标准 SHA-256 十六进制摘要（纯 Dart 实现，不引入额外依赖）。
String sha256Hex(String input) {
  final bytes = utf8.encode(input);
  final bitLen = bytes.length * 8;
  final padLen = ((56 - (bytes.length + 1) % 64) + 64) % 64;
  final msg = Uint8List(bytes.length + 1 + padLen + 8)
    ..setAll(0, bytes)
    ..[bytes.length] = 0x80;
  final bd = ByteData.sublistView(msg);
  bd.setUint64(msg.length - 8, bitLen, Endian.big);

  const hInit = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  const k = <int>[
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
  ];

  final h = List<int>.from(hInit);
  final w = List<int>.filled(64, 0);

  for (var offset = 0; offset < msg.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = bd.getUint32(offset + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr32(w[i - 15], 7) ^ _rotr32(w[i - 15], 18) ^ ((w[i - 15] & 0xffffffff) >>> 3);
      final s1 = _rotr32(w[i - 2], 17) ^ _rotr32(w[i - 2], 19) ^ ((w[i - 2] & 0xffffffff) >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }

    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];

    for (var i = 0; i < 64; i++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = (e & f) ^ ((~e) & g);
      final temp1 = (hh + s1 + ch + k[i] + w[i]) & 0xffffffff;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;

      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }

    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final out = StringBuffer();
  for (final v in h) {
    out.write(v.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString();
}
