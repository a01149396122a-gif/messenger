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
  StreamController<int>? _deliveries;
  StreamSubscription<Map<String, dynamic>>? _typingSub;
  StreamSubscription<Map<String, dynamic>>? _receiptSub;
  StreamSubscription<Map<String, dynamic>>? _deliverySub;

  /// بنسمع إشارات الكتابة في المحادثة دي. الـ stream بيقفل مع dispose.
  Stream<TypingEvent> watch(String chatId) {
    unawaited(dispose());
    final controller = StreamController<TypingEvent>.broadcast();
    _controller = controller;
    final receipts = StreamController<int>.broadcast();
    _receipts = receipts;
    final deliveries = StreamController<int>.broadcast();
    _deliveries = deliveries;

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
    _deliverySub = repository.deliveryReceiptSignals(chatId).listen((map) {
      // {user_id, chat_id, last_delivered_seq} — جهاز العضو ده استلم لحد الرقم ده.
      final uid = map['user_id'] as String?;
      if (uid != null && uid == myUserId) return;
      final seq = (map['last_delivered_seq'] as num?)?.toInt() ?? 0;
      if (seq <= 0 || deliveries.isClosed) return;
      deliveries.add(seq);
    });
    return controller.stream;
  }

  /// إشارات القراءة الجاية من الداتابيز (رقم آخر رسالة قرأها الطرف التاني).
  Stream<int> get receipts => _receipts?.stream ?? const Stream<int>.empty();

  /// إشارات التسليم: رقم آخر رسالة وصلت جهاز الطرف التاني (أو جهاز عضو).
  Stream<int> get deliveries =>
      _deliveries?.stream ?? const Stream<int>.empty();

  /// بنبعت "بيكتب". أي فشل بيتجاهل بهدوء — المؤشر مش مستاهل رسالة خطأ.
  ///
  /// [chatId] بيتبعت من اللي عنده المحادثة، مش متسوب على `watch` تكون
  /// اتنادت الأول: كان `send()` بيرجع بسكوت لو `_chatId` لسه null، يعني
  /// أول حروف المستخدم — قبل ما اشتراك القناة يخلص — مش بتبعت إشارة
  /// خالص، والمستخدم بيشوف «مفيش مؤشر» من غير أي سبب ظاهر.
  Future<void> send({required String chatId}) async {
    // مفيش `_chatId` احتياطي: أي نداء من غير محادثة يبقى خطأ كومبايل،
    // مش رجوع بسكوت كان بيخلي العيب مستخبي.
    await repository.sendTypingSignal(chatId);
  }

  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    if (controller != null && !controller.isClosed) await controller.close();
    final receipts = _receipts;
    _receipts = null;
    if (receipts != null && !receipts.isClosed) await receipts.close();
    final deliveries = _deliveries;
    _deliveries = null;
    if (deliveries != null && !deliveries.isClosed) await deliveries.close();
    await _typingSub?.cancel();
    _typingSub = null;
    await _receiptSub?.cancel();
    _receiptSub = null;
    await _deliverySub?.cancel();
    _deliverySub = null;
  }
}
