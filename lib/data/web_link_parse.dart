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

/// كود دعوة المجموعة من رابط ويب: `https://<الدومين>/#/join/<code>`،
/// وبنقبل كمان `?join=<code>` (أسهل في اللصق).
String? inviteCodeFromWebUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return null;
  final query = uri.queryParameters['join']?.trim();
  if (query != null && query.isNotEmpty) return query;
  final hash = uri.fragment.trim();
  if (hash.isEmpty) return null;
  final segments =
      hash.split('/').where((String part) => part.isNotEmpty).toList();
  if (segments.isEmpty) return null;
  if (segments.first == 'join' && segments.length >= 2) {
    final code = segments[1].trim();
    return code.isEmpty ? null : code;
  }
  if (segments.first.startsWith('join=')) {
    final code = segments.first.substring(5).trim();
    return code.isEmpty ? null : code;
  }
  return null;
}

/// رابط دعوة المجموعة على الويب من الدومين + الكود.
String webInviteLink(String baseUrl, String code) {
  final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  return '${base}#/join/$code';
}

/// رابط الدعوة اللي بيتنسخ: على الموبايل سكيم بيفتح التطبيق، وعلى الويب
/// رابط https بيفتح المتصفح (نفس قاعدة رابط المحادثة).
String inviteLinkFor(String baseUrl, String code, {required bool web}) =>
    web ? webInviteLink(baseUrl, code) : 'messenger://join/$code';
