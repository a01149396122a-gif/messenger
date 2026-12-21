import 'dart:async';

/// نسخة غير-ويب: مفيش روابط URL، ومفيش محادثة تتفتح منها.
class WebLinks {
  WebLinks._();

  static final WebLinks instance = WebLinks._();

  Stream<String> get opens => const Stream<String>.empty();

  void start() {}
}
