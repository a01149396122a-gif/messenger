import 'dart:async';

/// نسخة غير-ويب: مفيش روابط URL، ومفيش محادثة تتفتح منها.
class WebLinks {
  WebLinks._();

  static final WebLinks instance = WebLinks._();

  Stream<String> get opens => const Stream<String>.empty();

  /// أكواد دعوة المجموعات — مفيش روابط على غير الويب.
  Stream<String> get inviteOpens => const Stream<String>.empty();

  void start() {}

  /// مفيش URL على غير الويب: مفيش حاجة تتنضف.
  void consumeInvite() {}

  void consumeChat() {}
}
