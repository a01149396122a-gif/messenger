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

/// عنوان التطبيق اللي شغال دلوقتي على الويب: المجلد اللي فيه الصفحة، من غير
/// query ولا hash.
///
/// التطبيق بيتنشر تحت مسارات مختلفة (`/messenger-web/`،
/// `/messenger-web/preview/`، وبعدين دومين مخصص)، و`kWebAppUrl` ثابت على
/// عنوان واحد — فاللينك اللي بيتبني منه بيفتح نسخة تانية (أو الصفحة الرئيسية
/// اللي بترمي الـhash وترجّع قايمة المحادثات). بناخد المجلد من `Uri.base`:
/// نفس الحساب اللي بيعمله `googleWebRedirectUrl` لرجوع جوجل.
String webAppBaseUrlFrom(Uri base) {
  final String path = base.path;
  final String dir = path.isEmpty
      ? '/'
      : path.endsWith('/')
          ? path
          : path.substring(0, path.lastIndexOf('/') + 1);
  return base.replace(path: dir, query: '', fragment: '').toString();
}

/// رابط محادثة على الويب من الدومين + الـid.
///
/// **`?chat=` مش `#/chat/`:** التطبيق بيشيل الـhash من العنوان بعد الإقلاع
/// وقبل ما شاشة القايمة تقراه — اتأكدت على النسخة المنشورة: `#/chat/<id>`
/// بيوصل للقايمة، و`?chat=<id>` بيفتح المحادثة نفسها. والـquery بيفضل.
String webChatLink(String baseUrl, String chatId) {
  final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  return '$base?chat=$chatId';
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

/// رابط دعوة المجموعة على الويب من الدومين + الكود (نفس سبب `?join=` في
/// [webChatLink]).
String webInviteLink(String baseUrl, String code) {
  final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
  return '${base}?join=$code';
}

/// رابط الدعوة اللي بيتنسخ: على الموبايل سكيم بيفتح التطبيق، وعلى الويب
/// رابط https بيفتح المتصفح (نفس قاعدة رابط المحادثة).
String inviteLinkFor(String baseUrl, String code, {required bool web}) =>
    web ? webInviteLink(baseUrl, code) : 'messenger://join/$code';
