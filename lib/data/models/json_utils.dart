DateTime? parseDate(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  return DateTime.tryParse(value.toString());
}

DateTime parseDateOrNow(Object? value) => parseDate(value) ?? DateTime.now();

T enumFromString<T extends Enum>(List<T> values, Object? value, T fallback) {
  final raw = value?.toString();
  for (final item in values) {
    if (item.name == raw) return item;
  }
  return fallback;
}

Map<String, int> parseCounts(Object? value) {
  if (value is Map) {
    return value.map(
      (key, count) => MapEntry(
        key.toString(),
        count is num ? count.toInt() : int.tryParse('$count') ?? 0,
      ),
    );
  }
  return const {};
}
