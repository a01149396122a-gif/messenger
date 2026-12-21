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

  Stream<String> get opens => _opens.stream;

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
      final id = chatIdFromWebUrl(web.window.location.href);
      if (id != null && !_opens.isClosed) _opens.add(id);
    } catch (_) {
      // URL غريب: مفيش حاجة تتعمل.
    }
  }
}
