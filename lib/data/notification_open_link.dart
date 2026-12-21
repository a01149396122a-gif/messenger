/// معرّف المحادثة اللي المفروض تتفتح من لينك إشعار.
///
/// الإشعار على الويب بيفتح التطبيق على `?chat=<id>`، وأي لينك تاني أو قيمة
/// غريبة مش لازم تفتح حاجة — بنقبل شكل معرّف المحادثة (uuid) بس.
String? chatIdFromUri(Uri uri) {
  final raw = uri.queryParameters['chat']?.trim();
  if (raw == null || raw.isEmpty) return null;
  final match = RegExp(r'^[0-9a-fA-F][0-9a-fA-F-]{7,63}$');
  if (!match.hasMatch(raw)) return null;
  return raw;
}
