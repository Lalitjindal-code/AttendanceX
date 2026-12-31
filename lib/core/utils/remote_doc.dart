import 'package:cloud_firestore/cloud_firestore.dart';

/// Tolerant readers for remote Firestore documents. A malformed or legacy
/// field must degrade to a default, never crash a list screen.
String remoteString(
  Map<String, dynamic> data,
  String key, [
  String fallback = '',
]) {
  final value = data[key];
  return value is String ? value : fallback;
}

bool remoteBool(
  Map<String, dynamic> data,
  String key, [
  bool fallback = false,
]) {
  final value = data[key];
  return value is bool ? value : fallback;
}

DateTime? remoteDate(Map<String, dynamic> data, String key) {
  final value = data[key];
  return value is Timestamp ? value.toDate() : null;
}

List<dynamic> remoteList(Map<String, dynamic> data, String key) {
  final value = data[key];
  return value is List ? value : const [];
}

/// Chat messages from a remote doc: non-map entries are dropped and keys
/// coerced to strings, so one malformed entry cannot crash the thread.
List<Map<String, dynamic>> remoteMessages(Map<String, dynamic> data) {
  return [
    for (final entry in remoteList(data, 'messages'))
      if (entry is Map)
        {for (final e in entry.entries) e.key.toString(): e.value},
  ];
}

DateTime remoteMessageTime(Map<String, dynamic> message) {
  final value = message['timestamp'];
  return value is Timestamp
      ? value.toDate()
      : DateTime.fromMillisecondsSinceEpoch(0);
}

/// Capitalized status label; empty/malformed status uses [fallback].
String remoteStatusLabel(Object? status, String fallback) {
  final value = status is String ? status.trim() : '';
  if (value.isEmpty) return fallback;
  return '${value[0].toUpperCase()}${value.substring(1)}';
}
