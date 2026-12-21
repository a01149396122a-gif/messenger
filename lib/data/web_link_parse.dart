/// قراءة وبنا رابط محادثة على الويب.
///
/// الشكل اللي بنستخدمه: `https://<الدومين>/#/chat/<chat-id>`، وبنقبل
/// كمان `?chat=<chat-id>` (أسهل في اللصق من ناس كتير).
String? chatIdFromWebUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final query = uri.queryParameters['chat']?.trim();
  if (query != null && query.isNotEmpty) return query;
  final hash = uri.fragment.trim();
  if (hash.isEmpty) return null;
  final segments = hash.split('/').where((String part) => part.isNotEmpty).toList();
  if (segments.isEmpty) return null;
  if (segments.first == 'chat' && segments.length >= 2) return segments[1];
  if (segments.first.startsWith('chat=')) {
    final id = segments.first.substring(5).trim();
    return id.isEmpty ? null : id;
  }
  return null;
}

/// رابط محادثة على الويب من الدومين + الـid.
String webChatLink(String baseUrl, String chatId) {
  final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  return '${base}#/chat/$chatId';
}
