import '../domain/models/message.dart';

/// حالة الرسالة اللي بتظهر لصاحبها (العلامات جنب الساعة).
///
/// دي حالة مشتقة، مش مخزّنة: بتتحسب من (حالة الإرسال المحلية، seq الرسالة،
/// وسقفين جايين من السيرفر). السبب إن العلامة لازم تعكس الحقيقة الحالية،
/// ولو خزّناها في الرسالة كانت ممكن تبقى قديمة بعد إعادة تشغيل أو بعد ما
/// إشارة realtime تضيع.
/// أول رقم seq محلي — أي رقم من هنا وطالع مش من السيرفر.
///
/// `chat_screen` بيبدأ العدّاد من [localSeqFloor] عشان مايتعارضش مع seq حقيقي.
///
/// **رقم حرفي مش `1 << 40`**: على الويب (dart2js) الـint بيتحوّل لـdouble
/// والثابت `1 << 40` بيتحسب بعمليات ٣٢ بت فيطلع **صفر**، مش 2^40. النتيجة
/// كانت إن `seq < localSeqFloor` بتبقى `seq < 0` — يعني مستحيلة — فكل فقاعة
/// عندها seq حقيقي كانت بتتعامل كأنها بلا seq وتفضل ✓ واحدة للأبد.
const int localSeqFloor = 1099511627776; // 2^40

enum DeliveryState {
  /// لسه في الجهاز: مفيش نت، أو مستنية الطابور. الساعة.
  pending,

  /// مش عارفين. رسالة بلا seq حقيقي وبلا حالة محلية: نسخة كاش قديمة
  /// أو نسخة محلية ما اتأكدتش. الساعة هنا كذبة (بتقول «بتتبعت» لرسالة
  /// يمكن تكون وصلت واتقرت)، فالحالة دي بتتعرض من غير أي أيقونة.
  unknown,

  /// السيرفر حفظها (بقى لها seq) ومحدش قال إن جهاز حد استلمها. ✓ واحدة.
  sent,

  /// وصلت جهاز الطرف التاني (أو أجهزة كل أعضاء الجروب). ✓✓ رمادي.
  delivered,

  /// اتقرت. ✓✓ أزرق.
  read,

  /// فشلت فشل محتاج تدخّل المستخدم.
  failed,
}

/// ترتيب الحالات من الأقل للأعلى. العلامة مسموح لها تتقدم في الاتجاه ده
/// بس، وعمرها ما ترجع لورا في نفس الجلسة.
int deliveryRank(DeliveryState state) => switch (state) {
      DeliveryState.unknown => -1,
      DeliveryState.pending => 0,
      DeliveryState.sent => 1,
      DeliveryState.delivered => 2,
      DeliveryState.read => 3,
      DeliveryState.failed => -1,
    };

/// بتحدد الحالة اللي تتعرض.
///
/// [localStatus] مش null يعني الرسالة لسه محلية (مش على السيرفر)،
/// و[seq] ساعتها رقم محلي مؤقت (2^40) مش رقم حقيقي.
///
/// القاعدة اللي بتمنع الرجوع لورا:
///   - قرأ ⟹ استلم. لو السقفين مش متسقين (إشارة قراءة وصلت قبل إشارة
///     تسليم)، بناخد الأعلى في الاتنين بدل ما نعرض حالة أقل من الحقيقة.
///   - الرسالة اللي فوق سقف التسليم = ✓ واحدة، مهما كان السقف اللي قبلها.
DeliveryState deliveryStateOf({
  required MessageStatus? localStatus,
  required int seq,
  required int deliveredCeiling,
  required int readCeiling,
}) {
  if (localStatus == MessageStatus.failed) return DeliveryState.failed;
  // أي رسالة لسه محلية (sending أو ليها id محلي) ملهاش seq حقيقي.
  //
  // `seq >= localSeqFloor` كمان: الرسالة اللي لسه في الطابور/الكاش بيبقى
  // seq بتاعها رقم محلي ضخم (2^40+). لو وصلت هنا بـ`localStatus == null`
  // (نسخة كاش مثلًا) كانت بتتقرا كأنها «اتبعتت» (✓ واحدة) **للأبد**،
  // لأن سقف القراءة بيعدّي على أرقام حقيقية صغيرة وعمره ما بيوصل 2^40.
  if (localStatus != null) return DeliveryState.pending;
  // مفيش حالة محلية ومفيش seq حقيقي: الحالة مجهولة. زمان كانت بتترجع
  // `pending` (ساعة)، وده اللي خلّى كل نسخة كاش أو فقاعة قديمة تفضل
  // عليها ساعة أبدية. الشاشة بتحوّل `unknown` لـ«مفيش أيقونة».
  if (seq <= 0 || seq >= localSeqFloor) return DeliveryState.unknown;

  final read = readCeiling < 0 ? 0 : readCeiling;
  final delivered = deliveredCeiling < read ? read : deliveredCeiling;

  if (seq <= read) return DeliveryState.read;
  if (seq <= delivered) return DeliveryState.delivered;
  return DeliveryState.sent;
}

/// بيجمّع سقفين في اتجاه واحد بس (للأمام).
///
/// السقف بييجي من السيرفر بثلاث طرق: أول تحميل، إشارة realtime، ودورة
/// تأمين كل دقيقة. أي واحدة فيهم ممكن توصل متأخرة أو ناقصة، فلو خدنا
/// القيمة زي ما هي كان ممكن السقف ينزل والناس تشوف العلامة بترجع من
/// أزرق لرمادي.
class ReceiptCeilings {
  const ReceiptCeilings({this.delivered = 0, this.read = 0});

  final int delivered;
  final int read;

  ReceiptCeilings advancedBy({int? delivered, int? read}) {
    final nextRead = (read ?? this.read) > this.read ? (read ?? this.read) : this.read;
    final incomingDelivered = delivered ?? this.delivered;
    final nextDeliveredBase =
        incomingDelivered > this.delivered ? incomingDelivered : this.delivered;
    // قرأ ⟹ استلم: التسليم ما يقلش عن القراءة أبدًا.
    final nextDelivered =
        nextDeliveredBase > nextRead ? nextDeliveredBase : nextRead;
    return ReceiptCeilings(delivered: nextDelivered, read: nextRead);
  }

  @override
  String toString() => 'ReceiptCeilings(delivered: $delivered, read: $read)';

  @override
  bool operator ==(Object other) =>
      other is ReceiptCeilings &&
      other.delivered == delivered &&
      other.read == read;

  @override
  int get hashCode => Object.hash(delivered, read);
}
