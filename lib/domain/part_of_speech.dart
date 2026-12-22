const _posAliases = <String, String>{
  'n': 'n.',
  'noun': 'n.',
  'v': 'v.',
  'vt': 'v.',
  'vi': 'v.',
  'vlink': 'v.',
  'verb': 'v.',
  'adj': 'adj.',
  'a': 'adj.',
  'adjective': 'adj.',
  'adv': 'adv.',
  'adverb': 'adv.',
  'prep': 'prep.',
  'preposition': 'prep.',
  'pron': 'pron.',
  'pronoun': 'pron.',
  'conj': 'conj.',
  'conjunction': 'conj.',
  'num': 'num.',
  'ord': 'num.',
  'det': 'det.',
  'art': 'det.',
  'int': 'int.',
  'interj': 'int.',
  'modal': 'modal.',
  'aux': 'modal.',
};

/// 把 `vt. vi.`、`noun`、`n.` 等词性标记归一成标准词性分组。
String canonicalPartOfSpeech(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return 'other';

  final leading = RegExp(r'^((?:[A-Za-z]+\.\s*)+)').firstMatch(text);
  final source = leading?.group(1) ?? text;
  final tokens = RegExp(r'[A-Za-z]+')
      .allMatches(source)
      .map((match) => match.group(0)!.toLowerCase())
      .toList(growable: false);
  for (final token in tokens) {
    final mapped = _posAliases[token];
    if (mapped != null) return mapped;
  }
  return 'other';
}
