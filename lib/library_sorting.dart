import 'models.dart';

bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

/// 按数字段自然比较，例如 Episode 2 排在 Episode 10 前面。
int naturalCompare(String a, String b) {
  final left = a.toLowerCase();
  final right = b.toLowerCase();
  var i = 0;
  var j = 0;
  while (i < left.length && j < right.length) {
    final ca = left.codeUnitAt(i);
    final cb = right.codeUnitAt(j);
    if (_isDigit(ca) && _isDigit(cb)) {
      var i2 = i;
      var j2 = j;
      while (i2 < left.length && _isDigit(left.codeUnitAt(i2))) {
        i2++;
      }
      while (j2 < right.length && _isDigit(right.codeUnitAt(j2))) {
        j2++;
      }
      final na = left.substring(i, i2).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final nb = right.substring(j, j2).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      if (na.length != nb.length) return na.length.compareTo(nb.length);
      final numeric = na.compareTo(nb);
      if (numeric != 0) return numeric;
      i = i2;
      j = j2;
      continue;
    }
    if (ca != cb) return ca.compareTo(cb);
    i++;
    j++;
  }
  final remaining = (left.length - i).compareTo(right.length - j);
  if (remaining != 0) return remaining;
  return a.compareTo(b);
}

int? episodeNumber(String title) {
  final match = RegExp(r'\d+').firstMatch(title);
  return match == null ? null : int.tryParse(match.group(0)!);
}

List<Episode> sortEpisodesByMode(
  Iterable<Episode> episodes,
  LibrarySortMode mode, {
  List<String> customOrder = const [],
}) {
  final list = List<Episode>.from(episodes);
  switch (mode) {
    case LibrarySortMode.time:
      list.sort(_byTimeDesc);
    case LibrarySortMode.episode:
      list.sort(_byEpisodeNumber);
    case LibrarySortMode.name:
      list.sort(_byName);
    case LibrarySortMode.custom:
      final rank = <String, int>{};
      for (var i = 0; i < customOrder.length; i++) {
        rank.putIfAbsent(customOrder[i], () => i);
      }
      list.sort((a, b) {
        final ra = rank[a.dirPath];
        final rb = rank[b.dirPath];
        if (ra != null && rb != null) return ra.compareTo(rb);
        if (ra != null) return -1;
        if (rb != null) return 1;
        return _byTimeDesc(a, b);
      });
  }
  return list;
}

/// 过滤后的分集按系列分组，并按当前排序模式排列。
List<MapEntry<String, List<Episode>>> groupAndSortEpisodes(
  Iterable<Episode> episodes,
  LibrarySortMode mode,
  Map<String, List<String>> customOrder,
) {
  final grouped = <String, List<Episode>>{};
  for (final episode in episodes) {
    grouped.putIfAbsent(episode.series, () => []).add(episode);
  }

  final entries = <MapEntry<String, List<Episode>>>[];
  for (final group in grouped.entries) {
    entries.add(
      MapEntry(
        group.key,
        sortEpisodesByMode(
          group.value,
          mode,
          customOrder: customOrder[group.key] ?? const [],
        ),
      ),
    );
  }

  if (mode == LibrarySortMode.episode || mode == LibrarySortMode.name) {
    entries.sort((a, b) => naturalCompare(a.key, b.key));
  } else {
    entries.sort((a, b) {
      final latestA = _latestUpdate(a.value);
      final latestB = _latestUpdate(b.value);
      final byTime = latestB.compareTo(latestA);
      if (byTime != 0) return byTime;
      return naturalCompare(a.key, b.key);
    });
  }
  return entries;
}

DateTime _latestUpdate(List<Episode> episodes) {
  var latest = episodes.first.updatedAt;
  for (final episode in episodes.skip(1)) {
    if (episode.updatedAt.isAfter(latest)) latest = episode.updatedAt;
  }
  return latest;
}

int _byTimeDesc(Episode a, Episode b) {
  final byTime = b.updatedAt.compareTo(a.updatedAt);
  if (byTime != 0) return byTime;
  return naturalCompare(a.title, b.title);
}

int _byName(Episode a, Episode b) {
  final byName = naturalCompare(a.title, b.title);
  if (byName != 0) return byName;
  return b.updatedAt.compareTo(a.updatedAt);
}

int _byEpisodeNumber(Episode a, Episode b) {
  final aNumber = episodeNumber(a.title);
  final bNumber = episodeNumber(b.title);
  if (aNumber != null && bNumber != null) {
    final byNumber = aNumber.compareTo(bNumber);
    if (byNumber != 0) return byNumber;
  } else if (aNumber != null) {
    return -1;
  } else if (bNumber != null) {
    return 1;
  }
  final byName = naturalCompare(a.title, b.title);
  if (byName != 0) return byName;
  return b.updatedAt.compareTo(a.updatedAt);
}
