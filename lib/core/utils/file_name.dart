/// Makes a user-controlled label safe to embed in a file name:
/// path separators and other unsafe characters become underscores,
/// runs collapse, and an empty result falls back to [fallback].
String sanitizeFileNamePart(String value, {String fallback = 'semester'}) {
  final cleaned = value
      .trim()
      .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^[._]+|[._]+$'), '');
  return cleaned.isEmpty ? fallback : cleaned;
}
