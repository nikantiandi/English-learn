const _trackingQueryKeys = <String>{
  'fbclid',
  'gclid',
  'dclid',
  'msclkid',
  'mc_cid',
  'mc_eid',
  'ref',
  'si',
  'spm',
  'utm_campaign',
  'utm_content',
  'utm_medium',
  'utm_source',
  'utm_term',
  'vd_source',
};

String normalizeSourceGuid(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return '';
  if (value.startsWith('http://') || value.startsWith('https://')) {
    return normalizeSourceUrl(value);
  }
  return value;
}

/// 归一化用于“已生成”匹配的来源地址：忽略片段、追踪参数和参数顺序。
///
/// 当提供 [page] 且来源为 B 站链接时，将其合并为标准 `p` 查询参数（`p=1` 省略），
/// 避免在输入框手动指定“第 N 集”时误命中第 1 集或其他分 P。
String normalizeSourceUrl(String raw, {int? page}) {
  final value = raw.trim();
  if (value.isEmpty) return '';

  final uri = Uri.tryParse(value);
  if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
    return value;
  }

  final host = uri.host.toLowerCase();
  final isBilibili = host == 'bilibili.com' || host.endsWith('.bilibili.com');
  final query = <String, List<String>>{};
  for (final entry in uri.queryParametersAll.entries) {
    final key = entry.key.toLowerCase();
    if (_trackingQueryKeys.contains(key)) continue;
    if (isBilibili && key == 'p' && entry.value.length == 1) {
      if (entry.value.single.trim() == '1') continue;
    }
    query.putIfAbsent(key, () => <String>[]).addAll(entry.value);
  }
  if (isBilibili && page != null) {
    if (page <= 1) {
      query.remove('p');
    } else {
      query['p'] = <String>['$page'];
    }
  }

  final keys = query.keys.toList()..sort();
  final normalizedQuery = <String, List<String>>{
    for (final key in keys) key: query[key]!,
  };
  final port = uri.hasPort && uri.port != (uri.scheme == 'https' ? 443 : 80)
      ? uri.port
      : null;

  final trimmedPath = uri.path.replaceFirst(RegExp(r'/+$'), '');
  final normalizedPath = trimmedPath.isEmpty ? '/' : trimmedPath;

  return Uri(
    scheme: uri.scheme.toLowerCase(),
    host: host,
    port: port,
    path: normalizedPath,
    queryParameters: normalizedQuery.isEmpty ? null : normalizedQuery,
  ).toString();
}
