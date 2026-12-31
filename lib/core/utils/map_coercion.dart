/// Tolerant coercion for backup/sync maps.
///
/// JSON round-trips can turn ints into doubles and hand-edited or older
/// backups may store numbers as strings. Coerce those instead of crashing
/// mid-restore with a raw [TypeError]; genuinely invalid values raise a
/// [FormatException] naming the field so restore can fail cleanly.
int mapInt(Map<String, dynamic> map, String key, int fallback) {
  final value = map[key];
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final parsed = int.tryParse(value) ?? double.tryParse(value)?.toInt();
    if (parsed != null) return parsed;
  }
  throw FormatException('Field "$key" must be an integer', value);
}

int? mapIntOrNull(Map<String, dynamic> map, String key) =>
    map[key] == null ? null : mapInt(map, key, 0);

double mapDouble(Map<String, dynamic> map, String key, double fallback) {
  final value = map[key];
  if (value == null) return fallback;
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value);
    if (parsed != null) return parsed;
  }
  throw FormatException('Field "$key" must be a number', value);
}

bool mapBool(Map<String, dynamic> map, String key, bool fallback) {
  final value = map[key];
  if (value == null) return fallback;
  if (value is bool) return value;
  if (value is String) {
    if (value.toLowerCase() == 'true') return true;
    if (value.toLowerCase() == 'false') return false;
  }
  if (value is num) return value != 0;
  throw FormatException('Field "$key" must be a boolean', value);
}

String mapString(Map<String, dynamic> map, String key, String fallback) {
  final value = map[key];
  if (value == null) return fallback;
  if (value is String) return value;
  throw FormatException('Field "$key" must be a string', value);
}

String? mapStringOrNull(Map<String, dynamic> map, String key) {
  final value = map[key];
  if (value == null) return null;
  if (value is String) return value;
  throw FormatException('Field "$key" must be a string', value);
}

DateTime? mapEpochOrNull(Map<String, dynamic> map, String key) {
  if (map[key] == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(mapInt(map, key, 0));
}

DateTime mapEpoch(Map<String, dynamic> map, String key, {DateTime? fallback}) =>
    mapEpochOrNull(map, key) ?? fallback ?? DateTime.now();

List<String> mapStringList(
  Map<String, dynamic> map,
  String key, {
  List<String> fallback = const [],
}) {
  final value = map[key];
  if (value == null) return List.of(fallback);
  if (value is List) {
    return [
      for (final e in value)
        if (e is String)
          e
        else
          throw FormatException('Field "$key" must contain strings', e),
    ];
  }
  throw FormatException('Field "$key" must be a list', value);
}

List<int> mapIntList(
  Map<String, dynamic> map,
  String key, {
  List<int> fallback = const [],
}) {
  final value = map[key];
  if (value == null) return List.of(fallback);
  if (value is List) {
    return [
      for (final e in value) mapInt({'v': e}, 'v', 0),
    ];
  }
  throw FormatException('Field "$key" must be a list', value);
}
