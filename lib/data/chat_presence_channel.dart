import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'chat_repository.dart';
import '../core/settings/app_settings_store.dart';

/// حضور لحظي («متصل الآن» / «خرج») على قناة `presence:<chat id>`.
///
/// ليه قناة منفصلة عن `chat:<id>`: سياسة الاستقبال على قناة المحادثة
/// (patch_002) مسموحة للـ broadcast بس، والحضور محتاج `extension = 'presence'`
/// على realtime.messages. قناة لوحدها بتخلي الحضور يتضاف من غير ما نلمس
/// سياسة شغالة، وبتقدر تتقفل لوحدها لو احتجناه.
///
/// مفيش أي كتابة على الداتابيز هنا ومفيش مؤقت في الكود: الحالة بتتبعت
/// (track) مرة عند الاشتراك وكل مرة الاتصال يرجع، وسيرفر الريل تايم هو
/// اللي بيعمل النبضة ويبعت sync/join/leave.
///
/// الاستخدام:
/// ```dart
/// final presence = ChatPresenceChannel(
///   db: Supabase.instance.client,
///   chatId: widget.chat.id,
///   me: widget.me.id,
/// );
/// await presence.open();
/// presence.online.listen((ids) => setState(() => _online = ids));
/// // في dispose:
/// await presence.close();
/// ```
///
/// fallback: لو القناة ما اتصلتش (نت، صلاحية، نسخة سيرفر قديمة)، سيب
/// `lastSeenOf` و«آخر ظهور» زي ما هما. الشاشة بتفضّل الحضور اللحظي لما
/// يكون فيه معلومة، وبترجع لـ last_seen لما مفيش.
class ChatPresenceChannel implements ChatPresence {
  ChatPresenceChannel({
    required SupabaseClient db,
    required this.chatId,
    required this.me,
    this.key,
  }) : _db = db;

  final SupabaseClient _db;
  final String chatId;
  final String me;

  /// المفتاح اللي الحضور بيتسجّل تحته. الافتراضي هو معرّف المستخدم نفسه،
  /// فلو فتح على جهازين آخر حالة هي اللي تبان — وده المقصود: «متصل» مش
  /// «كام جهاز مفتوح».
  final String? key;

  /// هل نعلن حضورنا ونعرض حضور غيرنا؟
  ///
  /// القرار بييجي من `privacy_settings.last_seen` عبر
  /// `PrivacyPresenceCache` (المصدر الوحيد) — مفيش مفتاح محلي تاني.
  /// دالة ساكنة عشان الاختبار يتحقق من نفس القرار اللي القناة بتاخده من غير
  /// ما يحتاج سيرفر Supabase.
  @visibleForTesting
  static bool presenceAnnounceAllowed() =>
      AppSettingsStore.instance.presenceVisible.value;

  RealtimeChannel? _channel;
  final Set<String> _online = <String>{};
  final StreamController<Set<String>> _onlineController =
      StreamController<Set<String>>.broadcast();
  bool _closed = false;

  /// الأرقام اللي متصلة دلوقتي، في المحادثة دي بس.
  Stream<Set<String>> get online => _onlineController.stream;

  /// نسخة قراءة من الحالة الحالية — للرسم الأول قبل أي حدث.
  Set<String> get onlineUserIds => Set<String>.unmodifiable(_online);

  bool isOnline(String uid) => _online.contains(uid);

  /// بتفتح القناة وتشترك وتعلن الحضور. آمنة تتنادى أكتر من مرة.
  Future<void> open() async {
    if (_closed || _channel != null) return;
    // قناة خاصة (private) عشان سياسة presence في patch_108 تتطبّق فعلًا.
    final channel = _db.channel(
      'presence:$chatId',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onPresenceSync((_) => _publish());
    channel.subscribe((status, error) {
      if (_closed) return;
      if (status == RealtimeSubscribeStatus.subscribed) {
        // بيتنادى تاني بعد كل إعادة اتصال: بنعلن الحضور من جديد.
        unawaited(_track());
      } else if (status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut) {
        // القناة ماتت: منقولش حد متصل، والشاشة بترجع لـ last_seen.
        _publishEmpty();
      }
    });
    _channel = channel;
  }

  /// إعلان حضورنا مسموح؟ بيتقفل كمان لو الطرف التاني مايشوفش حضورنا.
  bool _announce = true;

  @override
  void setAnnounce(bool announce) {
    if (_announce == announce) return;
    _announce = announce;
    if (announce) {
      unawaited(_track());
    } else {
      // بنشيل وجودنا من القناة فورًا، مش بنستنى إعادة اتصال.
      unawaited(_channel?.untrack() ?? Future<void>.value());
    }
  }

  Future<void> _track() async {
    final channel = _channel;
    if (channel == null || _closed || !_announce) return;
    // «متصل الآن» مقفول من الإعدادات: مش بنعلن حضورنا.
    if (!presenceAnnounceAllowed()) return;
    try {
      await channel.track(<String, dynamic>{
        'user_id': me,
        'at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {
      // صلاحية أو نت: القناة هتحاول تاني مع إعادة الاتصال.
    }
  }

  void _publish() {
    final channel = _channel;
    if (channel == null || _closed) return;
    // بقاعدة التماثل: اللي مخبّي حضوره مش بيشوف حضور غيره كمان.
    if (!presenceAnnounceAllowed()) {
      _publishEmpty();
      return;
    }
    final next = <String>{};
    for (final state in channel.presenceState()) {
      for (final presence in state.presences) {
        final uid = presence.payload['user_id'];
        if (uid is String && uid.isNotEmpty) next.add(uid);
      }
    }
    _online
      ..clear()
      ..addAll(next);
    if (!_onlineController.isClosed) {
      _onlineController.add(Set<String>.unmodifiable(next));
    }
  }

  void _publishEmpty() {
    _online.clear();
    if (!_onlineController.isClosed) {
      _onlineController.add(const <String>{});
    }
  }

  /// بتشيل الحضور وتقفل القناة. لازم تتنادى في dispose الشاشة، لأن
  /// Supabase بيسمح بعدد قنوات محدود لكل اتصال.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final channel = _channel;
    _channel = null;
    _online.clear();
    if (!_onlineController.isClosed) await _onlineController.close();
    if (channel == null) return;
    try {
      await channel.untrack();
    } catch (_) {
      // القناة ممكن تكون ماتت أصلًا.
    }
    try {
      await _db.removeChannel(channel);
    } catch (_) {
      // نفس الحكاية: مفيش حاجة تتعمل لو القناة اتقفلت.
    }
  }
}
