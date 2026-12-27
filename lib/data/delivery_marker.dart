import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'batch_receipts.dart';
import 'chat_repository.dart';
import '../domain/models/chat_summary.dart';
import 'user_realtime.dart';

/// «الرسالة وصلت لجهازي» — بلاغ التسليم من ناحية المستقبِل.
///
/// العلامة ✓✓ الرمادية في واتساب معناها إن الجهاز التاني استلم الرسالة،
/// مش إن السيرفر قبلها. الجهاز هنا هو اللي لازم يقول، والسيرفر بيحفظ
/// الرقم لكل عضو (`chat_members.last_delivered_seq` — patch_085).
///
/// الخدمة دي بتسمع قناة المستخدم (`user:<uid>`)، وكل رسالة جديدة بتوصل
/// عليها (من أي محادثة، والشات مش مفتوح) معناها إن الجهاز ده استلم.
/// البلاغ مجمّع: 500 مللي لكل محادثة، وبعدين نداء واحد بأعلى رقم.
///
/// الفشل مش قاتل: لو النت قطع، الرسالة الجاية بترفع الرقم وبتغطي اللي
/// قبلها، وإعادة الاتصال بتعيد المحاولة.
class DeliveryMarker {
  DeliveryMarker._();

  static final DeliveryMarker instance = DeliveryMarker._();

  ChatRepository? _repository;
  String? _uid;
  StreamSubscription<Map<String, dynamic>>? _messagesSub;
  StreamSubscription<String>? _reconnectSub;

  /// chatId → أعلى seq مستني بلاغ.
  final Map<String, int> _pending = <String, int>{};

  /// chatId → أعلى seq بلّغنا عنه السيرفر خلاص (عشان ما نكررش النداء).
  final Map<String, int> _reported = <String, int>{};

  Timer? _flushTimer;

  /// 500 مللي: كفاية عشان دفعة رسايل ورا بعض تتبعت في نداء واحد، وقليلة
  /// عشان العلامة تتحول بسرعة زي واتساب.
  static const Duration _debounce = Duration(milliseconds: 500); // design-lint: ok (مؤقت أو مهلة، مش حركة)

  void start({required ChatRepository repository, required String uid}) {
    _repository = repository;
    if (_uid == uid && _messagesSub != null) return;
    _reset();
    _uid = uid;
    _messagesSub = UserRealtime.instance.messages.listen(_onSignal);
    _reconnectSub = UserRealtime.instance.reconnected.listen((_) {
      // الشبكة رجعت: أي بلاغ فشل قبل كده لسه في _pending، بنعيده فورًا.
      if (_pending.isNotEmpty) _schedule();
      // والإشارات اللي وصلت والتطبيق في الخلفية/الشبكة مقطوعة ضاعت خلاص —
      // القناة مابتبعتش اللي فات. من غير الـcatch-up ده العلامة ✓✓ كانت
      // بتفضل مكانها لحد ما المحادثة تتفتح (markNow من الشاشة).
      unawaited(_catchUp());
    });
  }

  void stop() {
    _reset();
    _repository = null;
  }

  void _reset() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pending.clear();
    _reported.clear();
    unawaited(_messagesSub?.cancel());
    _messagesSub = null;
    unawaited(_reconnectSub?.cancel());
    _reconnectSub = null;
    _uid = null;
  }

  void _onSignal(Map<String, dynamic> raw) {
    // الشكل مش مضمون: UserRealtime بيفك مستوى واحد، وممكن توصل الحمولة
    // متداخلة جوه `payload` حسب مسار البث. قبل كده كنا بنقرا الجذر بس —
    // لو الشكل المتداخل هو اللي وصل، seq بتطلع 0 والسطر اللي بيرجع بيرمي
    // البلاغ بصمت، والعلامة ✓✓ تفضل مكانها. notification_service بيفكّ
    // الاتنين، فالفرق بين المسارين كان ممكن يخفي عيب زي ده.
    final payload = _signalOf(raw);
    if (payload == null) return;
    final chatId = payload['chat_id'];
    final seq = (payload['seq'] as num?)?.toInt() ?? 0;
    final sender = payload['sender_id'];
    if (chatId is! String || chatId.isEmpty || seq <= 0) return;
    // رسالتي أنا: مالهاش لازمة، أنا مش مستقبِل.
    if (sender is String && sender == _uid) return;
    if (seq <= (_reported[chatId] ?? 0)) return;
    if (seq > (_pending[chatId] ?? 0)) _pending[chatId] = seq;
    _schedule();
  }

  /// الحمولة نفسها، سواء جت مسطّحة أو متداخلة جوه `payload`.
  ///
  /// بننزل لحد ٣ مستويات وبنسيب أول خريطة فيها `chat_id` أو `seq`؛ حمولة
  /// مسطّحة بترجع زي ما هي من أول لفة (نفس السلوك القديم)، والمتداخلة
  /// بتتفك بدل ما تترمي.
  Map<String, dynamic>? _signalOf(Map<String, dynamic> payload) {
    var map = payload;
    for (var depth = 0; depth < 3; depth++) {
      if (map.containsKey('seq') || map.containsKey('chat_id')) return map;
      final nested = map['payload'];
      if (nested is! Map) return null;
      map = Map<String, dynamic>.from(nested);
    }
    return null;
  }

  /// هل فيه catch-up شغال دلوقتي؟ (إعادة الاتصال بتيجي متكررة)
  bool _catchingUp = false;

  /// بيعوّض الإشارات اللي ضاعت والشبكة مقطوعة.
  ///
  /// القناة realtime مابتبعتش اللي فات، فالمستقبِل اللي كان أوفلاين مش
  /// عارف إن فيه رسايل جديدة عليه. هنا بنقرا آخر حالة كل محادثة من
  /// المستودع، وأي محادثة آخر رسالة فيها من حد تاني ولسه مابلّغناش عنها
  /// بنبلّغ بأعلى seq فيها — نفس اللي كان بيحصل لما الشات يتفتح.
  ///
  /// محدود بأول [catchUpChats] محادثة: دي الأحدث، والباقي بياخد بلاغه
  /// لما يتفتح. الفشل مش قاتل — إعادة الاتصال الجاية بتحاول تاني.
  static const int catchUpChats = 20;

  Future<void> _catchUp() async {
    final ChatRepository? repo = _repository;
    final String? uid = _uid;
    if (repo == null || uid == null || _catchingUp) return;
    _catchingUp = true;
    try {
      final List<ChatSummary> chats =
          await repo.loadChats(limit: catchUpChats);
      for (final ChatSummary chat in chats) {
        // الحساب اتغيّر أو الخدمة وقفت وإحنا بنلف: الأرقام دي مش بتاعته.
        if (_uid != uid) return;
        // آخر رسالة منيّ أنا: مفيش حاجة أبلّغ عنها.
        if (chat.lastSenderId == null || chat.lastSenderId == uid) continue;
        if (chat.seq <= (_reported[chat.id] ?? 0)) continue;
        await markNow(chat.id, chat.seq);
      }
    } catch (_) {
      // الشبكة لسه مش مستقرة: البلاغ الجاي (أو إعادة الاتصال الجاية) بيغطي.
    } finally {
      _catchingUp = false;
    }
  }

  /// بلاغ فوري لمحادثة مفتوحة (بعد catch-up أو فتح الشات مثلًا).
  Future<void> markNow(String chatId, int seq) async {
    if (chatId.isEmpty || seq <= 0) return;
    if (seq <= (_reported[chatId] ?? 0)) return;
    final repo = _repository;
    if (repo == null) return;
    try {
      final value = await repo.markDelivered(chatId: chatId, seq: seq);
      if (value > (_reported[chatId] ?? 0)) _reported[chatId] = value;
    } catch (_) {
      // نت أو صلاحيات: البلاغ الجاي (أو إعادة الاتصال) بيغطي الرقم ده.
    }
  }

  /// خطّافات اختبار: تحط أرقام في الطابور وتشغّل [_flush] من غير شبكة
  /// ولا مؤقتات.
  @visibleForTesting
  void debugQueue(Map<String, int> pending) {
    _pending.addAll(pending);
  }

  @visibleForTesting
  Future<void> debugFlushNow() => _flush();

  void _schedule() {
    _flushTimer ??= Timer(_debounce, () {
      _flushTimer = null;
      unawaited(_flush());
    });
  }

  /// عدد المحادثات في الدفعة الواحدة قبل ما نسمح للـevent loop يلف.
  ///
  /// كل `markDelivered` كتابة على القاعدة، وتريجر `tg_message_seq` بيمسك صف
  /// الشات لحد الـcommit — فسلسلة طويلة بلا فواصل بتخلي كل كتابة تستنى
  /// اللي قبلها (`pg_stat_statements`: mean ٢١٨ms · max ٧.٦ ثانية). التقسيم
  /// **مش بيرمي شغل**: كل محادثة بتتبعت، بس بين الدُفعات بنفسح للـloop.
  static const int flushChunk = 20; // design-lint: ok (حجم دفعة، مش حركة)

  /// للاختبارات: عدد النداءات اللي اتبعتت في آخر [_flush] (بيتصفّر كل مرة).
  @visibleForTesting
  int debugFlushes = 0;

  Future<void> _flush() async {
    final repo = _repository;
    if (repo == null || _pending.isEmpty) return;
    // الحساب ممكن يتغيّر وإحنا مستنيين رد السيرفر (خروج ودخول تاني).
    // قبل كده الأرقام كانت بتتكتب في خرائط الحساب الجديد وتتبعت باسمه.
    final String? uid = _uid;
    final batch = Map<String, int>.from(_pending);
    _pending.clear();
    debugFlushes = 0;
    final List<MapEntry<String, int>> entries = batch.entries.toList();
    for (int start = 0; start < entries.length; start += flushChunk) {
      // فسحة بين الدُفعات: النداءات اللي فاتت بتقدر تخلّص على القاعدة
      // والـloop بيرد على الواجهة في النص.
      if (start > 0) await Future<void>.delayed(Duration.zero);
      final int end = (start + flushChunk).clamp(0, entries.length);
      final List<MapEntry<String, int>> slice = entries.sublist(start, end);
      // نداء واحد للدُفعة لو الـrpc منشورة. لو مش منشورة (أو فشلت)،
      // بنكمّل محادثة محادثة — نفس السلوك القديم بالحرف، مفيش علامة تضيع.
      if (repo is BatchReceiptsRepository) {
        debugFlushes++;
        final bool done = await (repo as BatchReceiptsRepository)
            .markDeliveredBatch(
          chatIds: slice.map((MapEntry<String, int> e) => e.key).toList(),
          seqs: slice.map((MapEntry<String, int> e) => e.value).toList(),
        );
        if (done) {
          if (_uid != uid) return;
          for (final MapEntry<String, int> entry in slice) {
            if (entry.value > (_reported[entry.key] ?? 0)) {
              _reported[entry.key] = entry.value;
            }
          }
          continue;
        }
      }
      for (final entry in slice) {
        debugFlushes++;
        try {
          final value =
              await repo.markDelivered(chatId: entry.key, seq: entry.value);
          if (_uid != uid) return;
          if (value > (_reported[entry.key] ?? 0)) _reported[entry.key] = value;
        } catch (_) {
          // الحساب اتغيّر: مفيش معنى نرجّع أرقام الحساب القديم لقائمة الجديد.
          if (_uid != uid) return;
          // سايبين الرقم في _pending عشان المحاولة الجاية، من غير loop سريع.
          final queued = _pending[entry.key] ?? 0;
          if (entry.value > queued) _pending[entry.key] = entry.value;
        }
      }
    }
  }
}
