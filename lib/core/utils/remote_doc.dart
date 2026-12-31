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
