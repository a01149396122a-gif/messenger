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
/// query ولا hash — ولا `?` ولا `#` فاضيين في آخره.
///
/// التطبيق بيتنشر تحت مسارات مختلفة (`/messenger-web/`،
/// `/messenger-web/preview/`، وبعدين دومين مخصص)، و`kWebAppUrl` ثابت على
/// عنوان واحد — فاللينك اللي بيتبني منه بيفتح نسخة تانية (أو الصفحة الرئيسية
/// اللي بترمي الـhash وترجّع قايمة المحادثات). بناخد المجلد من `Uri.base`.
///
/// **بنبني النص بنفسنا مش بـ`Uri.replace`:** هناك `query: ''` و
/// `fragment: ''` بيسيبوا الفاصلين في العنوان (`?#`)، وأي حاجة تتضاف بعدهم
/// بتقع جوه الـfragment — بناء ٢٩٥ طلّع `…/messenger-web/?#?chat=<id>`،
/// والـ`chat` كان جوه الـhash و`location.search` فاضي، فالرابط رجع للقايمة.
String webAppBaseUrlFrom(Uri base) {
  final String path = base.path;
  final String dir;
  if (path.isEmpty || path.endsWith('/')) {
    dir = path.isEmpty ? '/' : path;
  } else {
    // آخر جزء مفيهوش نقطة = مجلد (`/preview`)، وفيه نقطة = ملف
    // (`index.html`) فالمجلد هو اللي قبله.
    final String last = path.substring(path.lastIndexOf('/') + 1);
    dir = last.contains('.')
        ? path.substring(0, path.lastIndexOf('/') + 1)
        : '$path/';
  }
  final String scheme = base.scheme.isEmpty ? 'https' : base.scheme;
  final String port = base.hasPort ? ':${base.port}' : '';
  return '$scheme://${base.host}$port$dir';
}

/// يشيل أي `#` أو `?` من عنوان قبل ما نضيف الـquery عليه، عشان ما يبقاش
/// `?#?chat=` (اللي بيحوّل الـquery لـfragment).
String _withoutQueryAndFragment(String url) =>
    url.split('#').first.split('?').first;

/// رابط محادثة على الويب من الدومين + الـid.
///
/// **`?chat=` مش `#/chat/`:** الشكلين بيتقروا (`chatIdFromWebUrl`)، بس
/// `?chat=` هو اللي التطبيق بيولّده. والاتنين بيتنضفوا من العنوان بعد الفتح
/// (`WebLinks.consumeChat`)، فمفيش كود بيفضل يعيد نفس الفتح مع كل ريفريش.
String webChatLink(String baseUrl, String chatId) {
  final String clean = _withoutQueryAndFragment(baseUrl);
  final String base = clean.endsWith('/') ? clean : '$clean/';
  return '$base?chat=${Uri.encodeQueryComponent(chatId)}';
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
  final String clean = _withoutQueryAndFragment(baseUrl);
  final String base = clean.endsWith('/') ? clean : '$clean/';
  return '$base?join=${Uri.encodeQueryComponent(code)}';
}

/// رابط الدعوة اللي بيتنسخ: على الموبايل سكيم بيفتح التطبيق، وعلى الويب
/// رابط https بيفتح المتصفح (نفس قاعدة رابط المحادثة).
String inviteLinkFor(String baseUrl, String code, {required bool web}) =>
    web ? webInviteLink(baseUrl, code) : 'messenger://join/$code';
