import 'dart:async';

import 'package:flutter/foundation.dart';

import 'chat_repository.dart';
import '../domain/models/avatar_update.dart';

/// مصدر واحد لصور البروفايلات وصور الجروبات في التطبيق كله.
///
/// ليه مش كل شاشة بتسأل لوحدها؟ لأن الصورة بتتغير من حساب تاني، ولازم
/// تتغير عندك **وانت فاتح التطبيق** (زي واتساب). الشاشات بتقرا من هنا،
/// والـ realtime بيحدّث هنا مرة واحدة، فكل الأماكن بتتغير مع بعض:
/// قايمة المحادثات، هيدر المحادثة، شاشة المكالمة، شيت المعلومات.
///
/// المسار اللي بيتخزن هو مسار التخزين (`avatar/<uid>/<file>`)، مش لينك:
/// اللينك بيتجاب وقت العرض وبيموت بعد ١٥ دقيقة.
class AvatarStore {
  AvatarStore._();

  static final AvatarStore instance = AvatarStore._();

  /// مسار صورة كل مستخدم زي ما وصلنا آخر مرة.
  final Map<String, String?> _userPaths = <String, String?>{};

  /// مسار صورة كل جروب.
  final Map<String, String?> _chatPaths = <String, String?>{};

  /// عدّاد بيتزوّد مع كل تغيير — الودجتس بتسمع عليه وتعيد البناء.
  final ValueNotifier<int> version = ValueNotifier<int>(0);

  final Map<String, Future<String?>> _inflight = <String, Future<String?>>{};

  ChatRepository? _repository;
  StreamSubscription<AvatarUpdate>? _sub;
  bool _started = false;
  int _scope = 0;
  bool get started => _started;

  /// بيتنادى مرة واحدة بعد الدخول، وبيتقفل عند الخروج.
  void start(ChatRepository repository) {
    _repository = repository;
    if (_started) return;
    _started = true;
    try {
      _sub = repository.watchAvatarUpdates().listen(
        _apply,
        onError: (_) {
          // الـ realtime مش حرج: الصور بتظهر من البيانات العادية،
          // والتحديث الفوري بيرجع لوحده لما القناة تعيد الاتصال.
        },
      );
    } catch (_) {
      // ريبو من غير realtime (اختبارات) — مفيش اشتراك
    }
    // الودجتس اللي اتركّبت قبل ما المتجر يبدأ سألت ومالقتش مسار وفضلت
    // على الافتراضي. النبضة دي هي اللي بتخليها تعيد السؤال مرة واحدة،
    // بدل ما تحتاج مؤقت أو إعادة بناء من برّه.
    _bump();
  }

  void stop() {
    _started = false;
    _scope++;
    final sub = _sub;
    _sub = null;
    unawaited(sub?.cancel());
    _userPaths.clear();
    _chatPaths.clear();
    _inflight.clear();
    _repository = null;
    _bump();
  }

  void _apply(AvatarUpdate update) {
    final uid = update.uid;
    if (uid != null) {
      setUser(uid, update.path);
      return;
    }
    final chatId = update.chatId;
    if (chatId != null) setChat(chatId, update.path);
  }

  /// تحديث محلي (بعد ما أنا نفسي أرفع صورة، أو لما بيانات الشاشة
  /// توصل بمسار أحدث).
  void setUser(String uid, String? path) {
    if (uid.isEmpty) return;
    if (_userPaths.containsKey(uid) && _userPaths[uid] == path) return;
    _userPaths[uid] = path;
    _bump();
  }

  void setChat(String chatId, String? path) {
    if (chatId.isEmpty) return;
    if (_chatPaths.containsKey(chatId) && _chatPaths[chatId] == path) return;
    _chatPaths[chatId] = path;
    _bump();
  }

  /// آخر مسار معروف لمستخدم من غير أي شبكة.
  String? userPath(String uid) {
    if (uid.isEmpty) return null;
    return _userPaths[uid];
  }

  bool hasUser(String uid) => _userPaths.containsKey(uid);

  bool hasChat(String chatId) => _chatPaths.containsKey(chatId);

  String? chatPath(String chatId) {
    if (chatId.isEmpty) return null;
    return _chatPaths[chatId];
  }

  /// مسار صورة المستخدم، ولو مش معروف بنسأل `profiles_public` مرة واحدة
  /// وبنحتفظ بالنتيجة. النداءات المتزامنة بتتجمّع في نفس الـ future.
  Future<String?> resolveUser(String uid) async {
    if (uid.isEmpty) return null;
    if (_userPaths.containsKey(uid)) return _userPaths[uid];
    final existing = _inflight[uid];
    if (existing != null) return existing;
    final repository = _repository;
    if (repository == null) return null;
    final scope = _scope;
    final future = () async {
      try {
        final path = await repository.publicAvatarPath(uid);
        if (scope != _scope) return null;
        // ممكن الـ realtime يكون وصل أحدث وهي في الطريق
        if (!_userPaths.containsKey(uid)) _userPaths[uid] = path;
        return _userPaths[uid];
      } catch (_) {
        return null;
      }
    }();
    _inflight[uid] = future;
    try {
      return await future;
    } finally {
      if (identical(_inflight[uid], future)) _inflight.remove(uid);
    }
  }

  void _bump() => version.value = version.value + 1;
}
