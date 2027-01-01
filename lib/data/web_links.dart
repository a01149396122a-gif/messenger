import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'web_link_parse.dart';

/// روابط المحادثات على الويب: التطبيق صفحة واحدة ومفيش راوتر، فبنقرا
/// الـURL (عند الفتح وعند أي تغيير في الـhash) وبنبعت الـchat id لشاشة
/// القايمة، وهي اللي بتفتح المحادثة بنفس مسار الإشعارات.
class WebLinks {
  WebLinks._();

  static final WebLinks instance = WebLinks._();

  final StreamController<String> _opens = StreamController<String>.broadcast();
  final StreamController<String> _invites =
      StreamController<String>.broadcast();

  Stream<String> get opens => _opens.stream;

  /// أكواد دعوة المجموعات من `#/join/<code>` (patch_142).
  Stream<String> get inviteOpens => _invites.stream;

  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    _check();
    web.window.addEventListener('hashchange', ((web.Event _) => _check()).toJS);
    web.window.addEventListener('popstate', ((web.Event _) => _check()).toJS);
  }

  void _check() {
    try {
      final href = web.window.location.href;
      final id = chatIdFromWebUrl(href);
      if (id != null && !_opens.isClosed) _opens.add(id);
      final code = inviteCodeFromWebUrl(href);
      if (code != null && !_invites.isClosed) _invites.add(code);
    } catch (_) {
      // URL غريب: مفيش حاجة تتعمل.
    }
  }

  /// يشيل كود الدعوة من عنوان الصفحة بعد ما الحوار يخلص.
  ///
  /// الكود اللي بيفضل في العنوان بيتقرا تاني في كل فتح للتطبيق (وكل
  /// `hashchange`/`popstate`)، فالحوار كان بيرجع يسأل «هتنضم؟» كل مرة،
  /// حتى بعد ما المستخدم انضم أو قال لأ. واتساب بيسأل مرة واحدة.
  /// `replaceState` مش `pushState`: مفيش خطوة زيادة في تاريخ المتصفح.
  void consumeInvite() => _stripParam('join');

  /// نفس الحكاية لرابط محادثة (`?chat=<id>`): الـid اللي بيفضل في العنوان
  /// بيفتح المحادثة تاني مع كل ريفريش.
  void consumeChat() => _stripParam('chat');

  void _stripParam(String name) {
    try {
      final web.Location loc = web.window.location;
      final Uri uri = Uri.parse(loc.href);
      final Map<String, List<String>> params =
          Map<String, List<String>>.of(uri.queryParametersAll);
      // الروابط القديمة أو المنسوخة بتيجي كمان بالشكل `#/join/<code>`،
      // والقراءة في `web_link_parse.dart` بتقبله — فلازم يتنضف هو كمان،
      // وإلا الحوار بيرجع مع كل فتح زي الـquery بالظبط.
      final List<String> segments = uri.fragment
          .trim()
          .split('/')
          .where((String part) => part.isNotEmpty)
          .toList();
      final bool inHash = segments.isNotEmpty &&
          (segments.first == name || segments.first.startsWith('$name='));
      final bool inQuery = params.containsKey(name);
      if (!inHash && !inQuery) return;
      params.remove(name);
      final String query = <String>[
        for (final MapEntry<String, List<String>> entry in params.entries)
          for (final String value in entry.value)
            '${Uri.encodeQueryComponent(entry.key)}='
                '${Uri.encodeQueryComponent(value)}',
      ].join('&');
      final String next = '${loc.origin}${loc.pathname}'
          '${query.isEmpty ? '' : '?$query'}${inHash ? '' : loc.hash}';
      web.window.history.replaceState(null, '', next);
    } catch (_) {
      // عنوان غريب: الرابط يفضل زي ما هو، والحوار هيتسأل تاني.
    }
  }
}
