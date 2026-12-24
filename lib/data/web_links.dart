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
}
