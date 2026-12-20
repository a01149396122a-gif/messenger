import 'dart:async';

import 'chat_repository.dart';

/// إشارة "بيكتب" من عضو تاني في نفس المحادثة.
class TypingEvent {
  const TypingEvent({required this.userId, required this.name, required this.at});

  final String userId;
  final String name;
  final DateTime at;
}

/// مؤشر الكتابة وإشارات القراءة: نفس قناة الرسايل بتاعة المحادثة.
///
/// قبل كده كان بيفتح قناة تانية بنفس الـ topic (`chat:<id>`)، وده كان
/// معناه إن كل حدث على المحادثة (رسالة، قراءة، تفاعل، كتابة) بيتسلّم
/// للجهاز مرتين، وبيتحسب مرتين في حدود Supabase. دلوقتي الرسايل و«بيكتب»
/// والقراءة كلهم على اشتراك واحد، والخدمة دي مجرد واجهة فوقه.
///
/// البث بيتبعت على قناة المحادثة بحدث اسمه typing، والصلاحية في الداتابيز
/// بتسمح بالحدث ده بس للأعضاء (patch_007).
class TypingService {
  TypingService({required this.repository, this.myUserId});

  final ChatRepository repository;

  /// عشان نفلتر إشارتنا نفسها (السيرفر بيبعت الحدث لكل المشتركين).
  final String? myUserId;

  StreamController<TypingEvent>? _controller;
  StreamController<int>? _receipts;
  StreamSubscription<Map<String, dynamic>>? _typingSub;
  StreamSubscription<Map<String, dynamic>>? _receiptSub;
  String? _chatId;

  /// بنسمع إشارات الكتابة في المحادثة دي. الـ stream بيقفل مع dispose.
  Stream<TypingEvent> watch(String chatId) {
    // إلغاء الاشتراك القديم **بدون** dispose(): dispose بيصفّر _chatId بعد
    // await، فكان بيحصل سباق يمسح المحادثة الجديدة ويخلي send() ترجع من
    // غير ما تبعت — يعني مؤشر «بيكتب» ما كانش يوصل للطرف التاني أبدًا.
    unawaited(_typingSub?.cancel());
    unawaited(_receiptSub?.cancel());
    final oldController = _controller;
    final oldReceipts = _receipts;
    _controller = null;
    _receipts = null;
    if (oldController != null && !oldController.isClosed) {
      unawaited(oldController.close());
    }
    if (oldReceipts != null && !oldReceipts.isClosed) {
      unawaited(oldReceipts.close());
    }
    _chatId = chatId;
    final controller = StreamController<TypingEvent>.broadcast();
    _controller = controller;
    final receipts = StreamController<int>.broadcast();
    _receipts = receipts;

    _typingSub = repository.typingSignals(chatId).listen((map) {
      final uid = map['user_id'] as String?;
      if (uid == null || uid == myUserId) return;
      if (controller.isClosed) return;
      controller.add(TypingEvent(
        userId: uid,
        name: (map['name'] as String?) ?? '',
        at: DateTime.now(),
      ));
    });
    _receiptSub = repository.readReceiptSignals(chatId).listen((map) {
      // الداتابيز بتبعت {user_id, chat_id, last_read_seq} لما حد يقرأ.
      final uid = map['user_id'] as String?;
      if (uid != null && uid == myUserId) return;
      final seq = (map['last_read_seq'] as num?)?.toInt() ?? 0;
      if (seq <= 0 || receipts.isClosed) return;
      receipts.add(seq);
    });
    return controller.stream;
  }

  /// إشارات القراءة الجاية من الداتابيز (رقم آخر رسالة قرأها الطرف التاني).
  Stream<int> get receipts => _receipts?.stream ?? const Stream<int>.empty();

  /// بنبعت "بيكتب". أي فشل بيتجاهل بهدوء — المؤشر مش مستاهل رسالة خطأ.
  Future<void> send() async {
    final chatId = _chatId;
    if (chatId == null) return;
    await repository.sendTypingSignal(chatId);
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) await controller.close();
    final receipts = _receipts;
    _receipts = null;
    if (receipts != null && !receipts.isClosed) await receipts.close();
    await _typingSub?.cancel();
    _typingSub = null;
    await _receiptSub?.cancel();
    _receiptSub = null;
    _chatId = null;
  }
}
