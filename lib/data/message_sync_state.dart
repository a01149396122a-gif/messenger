import '../domain/models/message.dart';
import 'sync_limits.dart';

/// حالة مزامنة محادثة واحدة.
///
/// الفكرة: المخزن (seq → رسالة) ومؤشرين مختلفين تمامًا:
///
/// - [cursor]: "آخر رسالة عندنا **بشكل متصل**". بيتقدّم بس على seq متتالية
///   موجودة فعلًا في المخزن، عشان فجوة (إشارة وصلت لـ 5000 واحنا على 100)
///   ما تتحوّلش لضياع دائم لـ 101..4999.
/// - [revCursor]: أعلى revision شفناه. ده مؤشر التغييرات: التعديل والحذف
///   بيزوّدوا revision من غير ما seq يتغيّر، فالسحب بيه بيجيب الجديد
///   والمتعدّل والمحذوف في نفس الاستعلام.
///
/// الكلاس ده منطق صافي (مفيش Supabase ولا ودجت) عشان يتختبر لوحده —
/// قبل كده كان الكود ده جوه closure في الريبو ومحدش كان بيقدر يختبره.
class MessageSyncState {
  MessageSyncState({
    int afterSeq = 0,
    int afterRevision = 0,
    this.capacity = kMaxHeldMessages,
  })
      : _cursor = afterSeq < 0 ? 0 : afterSeq,
        _revCursor = afterRevision < 0 ? 0 : afterRevision;

  /// أقصى عدد رسائل بنحتفظ بيهم في الذاكرة للمحادثة المفتوحة.
  final int capacity;

  final Map<int, ChatMessage> _buffer = <int, ChatMessage>{};
  int _cursor;
  int _revCursor;

  /// آخر seq متصل عندنا.
  int get cursor => _cursor;

  /// أعلى revision شفناه.
  int get revCursor => _revCursor;

  bool get isEmpty => _buffer.isEmpty;
  int get length => _buffer.length;

  /// أعلى seq في المخزن — مش المؤشر. الفرق بينهم هو اللي بيمنع الفجوات.
  int get maxSeq =>
      _buffer.isEmpty ? 0 : _buffer.keys.reduce((a, b) => a > b ? a : b);

  /// الرسائل مرتبة بالـ seq (الترتيب اللي الشاشة بترسمه).
  List<ChatMessage> get ordered {
    final list = _buffer.values.toList()
      ..sort((a, b) => a.seq.compareTo(b.seq));
    return list;
  }

  ChatMessage? at(int seq) => _buffer[seq];

  /// بيحط/يستبدل رسالة **من غير** ما يحرّك مؤشر الاتصال.
  /// بيتستخدم في إعادة قراءة آخر الرسايل (تعديل أو حذف حصل واحنا بعيد).
  void upsert(ChatMessage message) => _put(message);

  /// الصفحة الأولى (آخر [limit] رسالة). متصلة ببعضها، فالمؤشر يروح لآخرها.
  void seedInitial(List<ChatMessage> rows) {
    for (final message in rows) {
      _put(message);
    }
    _cursor = maxSeq;
  }

  /// صفحة تغييرات (كل اللي revision بتاعه أكبر من [revCursor]).
  ///
  /// المؤشر **مش** بيتقفز لآخر seq هنا: الصفحة دي ممكن تكون جابت تعديلات
  /// لرسايل قديمة، أو تكون بدأت من نص المحادثة. المؤشر بيتقدّم بس على
  /// الرسايل المتصلة (advanceCursor)، وإلا كانت أول صفحة هتعلّم المحادثة
  /// "مقروءة بالكامل" وتضيّع أي فجوة حقيقية.
  void applyChanges(List<ChatMessage> rows) {
    for (final message in rows) {
      _put(message);
    }
    advanceCursor();
  }

  /// رسالة واحدة اتجابت بالسؤال عنها (سدّ فجوة). المؤشر بيتقدّم
  /// لو الفجوة بقت متصلة، وإلا بيفضل مكانه لحد ما اللي قبلها يوصل.
  void applySingle(ChatMessage message) {
    _put(message);
    advanceCursor();
  }

  /// رسالة وصلت **مع حدث البث نفسه** (من غير أي طلب شبكة).
  ///
  /// بترجّع `true` لو الرسالة دخلت المخزن. الحالتين:
  ///
  /// - seq موجود عندنا (تعديل أو حذف أو نفس الرسالة تاني) → بنستبدلها في
  ///   مكانها.
  /// - seq جديد ومساوي لـ cursor + 1 → بنضيفها والمؤشر بيتقدّم.
  ///
  /// وأي حالة تانية (seq بعيد عن المؤشر) معناها فيه رسالة في النص مش عندنا:
  /// بترجّع `false` من غير ما تلمس المخزن، واللي بينادي بيعمل مزامنة عادية
  /// تجيب الناقص. كده البث السريع ما بيحوّلش فجوة لضياع دائم.
  /// إيه اللي إشارة البث بتطلبه من العميل؟
  ///
  /// التريجر المنشور بيبعت `{chat_id, seq, event}` **من غير صف الرسالة**،
  /// والعميل كان بيدوّر على `msg` وبس: كل إشارة بترجع false فيسقط على
  /// `catchUp` بعد ٥٠٠ مللي — والـcatchUp بيمشي على مؤشر `revision`، فأي
  /// تحديث لرسالة قديمة (حذف للجميع، تعديل) `revision` بتاعها أقل من أعلى
  /// revision شفناه، فالرسالة ما بتتقراش أبدًا والنص بيفضل ظاهر.
  ///
  /// الحل: الإشارة نفسها فيها `seq` — بنقرا الرسالة دي بالظبط.
  static MessageSignalAction actionFor(Map<String, dynamic>? signal) {
    if (signal == null) return MessageSignalAction.catchUp;
    if (signal['truncated'] == true) return MessageSignalAction.catchUp;
    if (signal['msg'] is Map) return MessageSignalAction.applyInline;
    final seq = signal['seq'];
    if (seq is num && seq > 0) return MessageSignalAction.readSeq;
    return MessageSignalAction.catchUp;
  }

  bool applyBroadcast(ChatMessage message) {
    final existing = _buffer[message.seq];
    if (existing == null && message.seq != _cursor + 1) return false;
    _put(message);
    advanceCursor();
    return true;
  }

  /// بيقدّم المؤشر خطوة خطوة على الرسائل المتصلة اللي عندنا.
  void advanceCursor() {
    while (_buffer.containsKey(_cursor + 1)) {
      _cursor++;
    }
  }

  /// بيسيب أحدث [capacity] رسالة وبيرمي الأقدم.
  void trim() {
    if (_buffer.length <= capacity) return;
    final keys = _buffer.keys.toList()..sort();
    final drop = keys.length - capacity;
    for (var i = 0; i < drop; i++) {
      _buffer.remove(keys[i]);
    }
  }

  /// بيشيل الرسائل اللي عدّى وقتها (رسايل المحادثة المختفية).
  ///
  /// المؤشرين مابيرجعوش لورا: الرسالة اللي اختفت مش هترجع تاني، والـ seq
  /// بتاعها بيفضل محسوب كأنه وصلنا — وإلا كل فتح للشات كان هيحاول يجيبها
  /// من السيرفر من تاني (وهو مش هيرجّعها أصلًا).
  /// بترجّع `true` لو اتشال حاجة، عشان الشاشة تعرف إنها لازم ترسم تاني.
  /// [keep] = معرّفات الرسايل المحفوظة («احتفظ بالرسالة»): بتفضل حتى لو
  /// `expires_at` عدّى، زي واتساب. من غيرها السلوك القديم بالحرف.
  ///
  /// الشيل بيرجع يشتغل عليها أول ما تخرج من المحفوظات، لأن [keep] بتتحسب
  /// من جديد في كل نداء — مفيش رسالة بتفضل في الذاكرة للأبد.
  bool pruneExpired(DateTime now, {Set<String> keep = const <String>{}}) {
    final gone = _buffer.values
        .where((m) => m.isExpiredAt(now) && !keep.contains(m.id))
        .toList();
    if (gone.isEmpty) return false;
    for (final message in gone) {
      _buffer.remove(message.seq);
    }
    return true;
  }

  void _put(ChatMessage message) {
    _buffer[message.seq] = message;
    if (message.revision > _revCursor) {
      _revCursor = message.revision;
    }
  }
}

/// اللي إشارة البث بتطلبه: تطبيق الصف اللي جوه الإشارة، أو قراءة رسالة
/// واحدة بالـ`seq`، أو مزامنة كاملة.
enum MessageSignalAction { applyInline, readSeq, catchUp }
