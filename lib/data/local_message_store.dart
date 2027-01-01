import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show compute, kIsWeb, visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/message.dart';
import 'chat_font_loader_io.dart'
    if (dart.library.js_interop) 'chat_font_loader_web.dart';
import 'message_delivery.dart';
import 'perf_log.dart';
import 'sync_limits.dart';
import 'wall_clock.dart';

/// كاش محلي بسيط لآخر الرسائل، عشان الشات يفتح فورًا بدون نت.
///
/// المفاتيح مربوطة بالمستخدم الحالي: من غير كده، حساب تاني بيدخل على نفس
/// الجهاز بيشوف كاش الأول — وده تسريب مش مجرد خلل عرض.
///
/// كمان بنحفظ [revision] لكل محادثة: من غيره، أي شات متخزّن كان بيعيد تنزيل
/// تاريخ المحادثة كله عند الفتح (السحب بيعتمد على revision مش على seq).
class LocalMessageStore {
  static const int maxPerChat = kMaxHeldMessages;

  /// بيحدده app.dart عند تسجيل الدخول، وبيتشال عند الخروج.
  static String? currentUser;

  static String get _scope => currentUser ?? 'anon';

  /// للتجربة: بيتستبدل بدالة بتتأخر في الرد عشان نتأكد إن تغيير المستخدم
  /// في نص الطلب مش بيكتب (أو بيقرا) في مكان حساب تاني.
  @visibleForTesting
  static Future<SharedPreferences> Function() debugPrefs =
      SharedPreferences.getInstance;

  String _key(String chatId) => 'msgs_v2_${_scope}_$chatId';
  String _revKey(String chatId) => 'rev_v1_${_scope}_$chatId';
  String _hiddenKey(String chatId) => 'hidden_v1_${_scope}_$chatId';

  /// أعلى `seq` اتخفت في المحادثة («حذف عندي»).
  ///
  /// المخفي بيتخزن كمعرّفات بس، والقايمة عندها `chats.seq` ومش عندها
  /// معرّف آخر رسالة — فمن غير الرقم ده الصف ما يعرفش إن آخر رسالة
  /// بيعرضها هي نفسها اللي اتخفت، ويفضل يعرضها بعد الحذف.
  String _hiddenSeqKey(String chatId) => 'hseq_v1_${_scope}_$chatId';

  /// آخر `cleared_seq` عرفناه للمحادثة (مسح المحادثة عندي).
  ///
  /// السيرفر بيفلتر الرسايل اللي تحته، بس الكاش المحلي كان بيفضل يعرضها:
  /// المسح من جهاز تاني (أو بعد إعادة فتح التطبيق) كان بيرجّع الرسايل
  /// القديمة من القرص — الكتابة كانت صح والقراءة من الكاش هي الناقصة.
  String _clearedKey(String chatId) => 'clr_v1_${_scope}_$chatId';

  /// «حذف عندي» اتطلب والمهلة لسه ما خلصتش.
  ///
  /// الطلب بيوصل السيرفر بعد مهلة التراجع (٦ ثواني)، ولو التطبيق اتقفل أو
  /// اتعمله reload في النص المؤقت بيموت والطلب ما بيتبعتش — فالرسالة ترجع
  /// تاني في الفتحة الجاية كأن المستخدم ما داسش. المعرّفات دي بتتكمّل في
  /// أول فتحة.
  String _pendingHideKey(String chatId) => 'pendhide_v1_${_scope}_$chatId';

  /// بصمة صغيرة عن آخر لقطة محفوظة: مع أي revision اتكتبت، وأعلى seq فيها،
  /// وعدد رسايلها.
  ///
  /// مفتاح لوحده (مش جوه اللقطة) عن قصد: أي بيلد قديم ما بيعرفوش فبيتجاهله
  /// زي ما هو، والرجوع لنسخة قديمة بيمسحه بالمسح العادي. اللي بيقراه
  /// بيقدر يعرف `afterSeq`/`afterRevision` بتوع المزامنة من قراءة صغيرة
  /// بدل ما يستنى فك اللقطة كلها.
  String _hintKey(String chatId) => 'hint_v1_${_scope}_$chatId';

  /// أقصى عدد معرّفات مخفية بنحفظها لكل محادثة.
  ///
  /// الطقم بيكبر مع كل «حذف عندي»، ومفيش داعي نحتفظ بكل تاريخ المحادثة:
  /// اللي بيعدّي الحد بيتشال من الأقدم، والرسالة اللي خرجت من الكاش
  /// أصلًا مش محتاجة فلتر.
  static const int maxHiddenPerChat = 500;

  /// طابور كتابة لكل محادثة في نفس المخزن: الكتابات بتتنفذ بترتيب بدايتها.
  ///
  /// من غير الطابور، حفظين لنفس المحادثة بيتداخلوا: المؤقت (٢ ثانية بعد
  /// آخر تغيير) بيبدأ حفظ، وبعده المستخدم بيقفل الشات فـ`dispose` بيبدأ
  /// حفظ تاني. الاتنين بيعملوا `encode` على isolate تاني، فلو الأول خلص
  /// بعد التاني بيكتب لقطة أقدم فوق الأحدث — والـrevision بتاع الأحدث
  /// بيفضل على القرص، فالمزامنة بعدها بتفترض إن الرسايل دي متخزّنة
  /// وتتخطّاها للأبد.
  ///
  /// الطابور على مستوى المخزن مش static: الشاشة الواحدة بتحفظ من مكانين
  /// (المؤقت والقفل) بنفس المخزن، وده اللي بيسابق. الكتابة اللي بتتعلّق
  /// (منصة ما بتردّش) ما تسدّش طابور شاشة تانية.
  final Map<String, Future<bool>> _writeQueue = <String, Future<bool>>{};

  /// جيل الكتابة لكل مفتاح: بيتزوّد مع كل حفظ، وبنكتب بس لو مفيش أحدث
  /// منه اتكتب. الطابور لوحده كفاية، والجيل ده شبكة أمان لو الترتيب اتغيّر
  /// بعدين (مثلاً حفظ اتفوّض قبل التاني).
  final Map<String, int> _startedGeneration = <String, int>{};
  final Map<String, int> _writtenGeneration = <String, int>{};

  /// الجيل اللي بيتنفّذ دلوقتي فعلاً لكل مفتاح (`null` = مفيش كتابة شغّالة).
  ///
  /// [_writeStartedAt] لوحدها ما تقولش إن الكتابة لسه شغّالة: بتفضل متسجّلة
  /// بعد ما تخلص كمان. من غير العلم ده، أي حفظ بييجي بعد [writeTimeout] من
  /// اللي قبله — وده الحالة الطبيعية مع debounce ثانيتين — كان بيتحسب
  /// «تعليق» في [stalledWrites] وفي `PerfLog`، والرقم المسجّل كان **وقت
  /// انتظار الطابور** مش زمن الكتابة.
  final Map<String, int> _writeInFlight = <String, int>{};

  /// جيل المسح: `clear` بيزوّده، فأي حفظ بدأ قبله وما كتبش لسه بيتلغي بدل
  /// ما يرجّع رسايل محادثة اتقفلت (خروج من جروب أو تسجيل خروج).
  ///
  /// static لأن المسح بييجي من مخزن تاني (`purgeLeftChat` بيعمل واحد)
  /// والحفظ المعلّق ممكن يكون في مخزن الشاشة.
  static final Map<String, int> _purgeGeneration = <String, int>{};

  /// جيل المسح الشامل (تسجيل الخروج): `clearAllUsers` بيزوّده.
  ///
  /// المسح ده بيمشي على المفاتيح واحد واحد، وأي حفظ بدأ قبله ومستني
  /// `await` جوّه `_writeSnapshot` (قراءة التخزين أو فك الترميز) كان
  /// بيكمّل ويكتب الرسايل تاني على القرص بعد ما الحساب اتسجّل خروجه.
  /// فحص الجيل ده بيوقف الكتابة دي.
  static int _globalPurge = 0;

  /// سقف استنى الكتابة اللي قبلها في الطابور.
  ///
  /// المنصة لو سكتت (مفيش رد على الـ`commit`)، الحفظ الجديد ما يستناش
  /// للأبد: بعد السقف بيكتب لقطته على طول من غير ما يستنى. اللي حصل
  /// بيتسجل في [stalledWrites] وفي `PerfLog` — عشان المنصة اللي بتسكت
  /// تبان كرقم مش كلغز. اللقطة اللي اتأخرت مش بتترمي: هي بتتنفذ في
  /// الخلفية، والجيل بيمنعها تكتب فوق الأحدث لو وصلت متأخرة.
  ///
  /// السقف بيتقاس بالساعة مش بمؤقت: مؤقت كان هيفضل معلّق في أي اختبار
  /// ودجت بيسيب كتابة شغّالة، و`flutter_test` بيفشّل الاختبار عليه.
  @visibleForTesting
  static Duration writeTimeout =
      const Duration(seconds: 3); // design-lint: ok (مهلة كتابة، مش حركة)

  /// عدد المرات اللي الطابور اتخطّى فيها [writeTimeout] — تشخيص.
  ///
  /// بيعَدّ بس لما تكون فيه كتابة **شغّالة فعلًا** عدّت السقف. الفجوة بين
  /// حفظين متباعدين مش تعليق.
  static int stalledWrites = 0;

  /// عدد نداءات الحفظ. صفر معناها إن المشكلة في اللي بينادي مش في الكتابة.
  static int saveCalls = 0;

  /// آخر مسار نادى الحفظ ('chat' / 'none').
  ///
  /// لما الكاش ما يتكتبش، السؤال الأول: هل `save` اتندى أصلًا؟ والتاني:
  /// مين نداه. من غير السطر ده الاتنين مش معروفين.
  static String lastSaveSource = 'none';

  /// وقت آخر كتابة نجحت فعلًا.
  static DateTime? lastWriteOkAt;

  /// تقرير تشخيصي لشاشة الإعدادات (وضع التطوير بس).
  static Future<String> debugReport() async {
    final StringBuffer out = StringBuffer()
      ..writeln('saveCalls: $saveCalls')
      ..writeln('lastSaveSource: $lastSaveSource')
      ..writeln('lastWriteOkAt: ${lastWriteOkAt?.toIso8601String() ?? 'never'}')
      ..writeln('stalledWrites: $stalledWrites');
    if (writeFailures.isEmpty) {
      out.writeln('writeFailures: none');
    } else {
      out.writeln('writeFailures:');
      writeFailures.forEach((String k, int v) => out.writeln('  $k: $v'));
    }
    try {
      final prefs = await debugPrefs();
      final List<String> keys = prefs
          .getKeys()
          .where((String k) => k.startsWith('msgs_v2_'))
          .toList();
      out.writeln('cacheKeys: ${keys.length}');
      for (final String k in keys.take(5)) {
        final String tail = k.length > 16 ? k.substring(k.length - 16) : k;
        out.writeln('  …$tail: ${prefs.getString(k)?.length ?? 0} chars');
      }
    } catch (e) {
      out.writeln('cacheKeys: error $e');
    }
    return out.toString();
  }

  /// أسباب ما اتكتبتش اللقطة، بعدّاد لكل سبب.
  ///
  /// السؤال اللي بيفضل مفتوح لما الرسايل ما تظهرش على القرص: هل `save`
  /// مااتنداش أصلًا، ولا اتندى ورفض نفسه؟ من غير سبب مكتوب الاتنين
  /// بيبانوا زي بعض. أول ظهور لكل سبب بيتسجل في `PerfLog` مرة واحدة بس —
  /// عشان اللوج ما يتضخّمش.
  static final Map<String, int> writeFailures = <String, int>{};

  static void _noteFailure(String reason) {
    final int n = (writeFailures[reason] ?? 0) + 1;
    writeFailures[reason] = n;
    if (n == 1) {
      unawaited(PerfLog.record('cache_write_failed_$reason', n));
    }
  }

  /// بداية الكتابة المعلّقة لكل مفتاح (بتتقاس بيها مدة الوقفة).
  final Map<String, DateTime> _writeStartedAt = <String, DateTime>{};

  /// للاختبارات: جيل المسح والعدّاد static، فحالة اختبار بتسرّب للي بعده.
  @visibleForTesting
  static void debugResetWrites() {
    _purgeGeneration.clear();
    _globalPurge = 0;
    stalledWrites = 0;
    saveCalls = 0;
    writeFailures.clear();
    writeTimeout = const Duration(seconds: 3); // design-lint: ok (مهلة كتابة)
  }

  /// [keep] = معرّفات الرسايل المحفوظة: بتفضل في الكاش حتى لو وقتها
  /// عدّى. اللي مش في [keep] بيتشال زي الأول، فالكاش مش بيتضخّم.
  Future<List<ChatMessage>> load(
    String chatId, {
    Set<String> keep = const <String>{},
    bool dropExpired = true,
    int maxSeq = 0,
  }) async {
    // المفتاح والنطاق بيتحسبوا قبل الـawait: `getInstance` ممكن تاخد وقت،
    // ولو المستخدم سجّل خروج (أو حساب تاني دخل) في النص، الحساب بعد
    // الـawait كان بيقرا مفتاح حساب تاني — أو بيرجّع كاش حساب تاني.
    final key = _key(chatId);
    final scope = _scope;
    try {
      // قراءة التخزين نفسها ممكن تفشل (منصة مش مدعومة، تهيئة لسه ما
      // خلصتش): فشلها معناها «مفيش كاش»، مش استثناء في وش فتح الشات.
      final prefs = await debugPrefs();
      if (scope != _scope) return <ChatMessage>[];
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return <ChatMessage>[];
      // الرسايل اللي المستخدم أخفاها («حذف عندي»): السيرفر مش بيرجّعها
      // أبدًا، بس الكاش المحلي كان لسه بيرجّعها — فالرسالة تختفي وتفضل
      // مخفية على السيرفر، وبعد الخروج والدخول ترجع من الكاش. الفلتر هنا
      // هو اللي بيخليها مخفية فعلاً من غير ما نمسح الكاش كله.
      final hidden = _decodeHidden(prefs.getString(_hiddenKey(chatId)));
      // الرسايل اللي تحت `cleared_seq` اتمسحت من عندي: السيرفر مش
      // بيرجّعها، والكاش كان بيرجّعها.
      final cleared = prefs.getInt(_clearedKey(chatId)) ?? 0;
      // الفك بيتنفّذ على isolate تاني لما النص كبير: `jsonDecode` +
      // `fromMap` لكل رسالة + الترتيب كانوا بيتنفّذوا على الـUI isolate
      // جوه `initState` شاشة المحادثة، يعني أول فريم بعد الضغطة على
      // المحادثة (وسط حركة فتح الشاشة) كان واقف لحد ما يخلص.
      //
      // تحت السقف ده بنفك على طول: isolate بيكلّف أكتر من الفك نفسه
      // في الشات القصير، ومش عايزين ندفع تمنه في كل شات صغير.
      final messages = await _decode(raw, keep, dropExpired);
      final ceiling = maxSeq > 0 ? maxSeq : 0;
      if (hidden.isEmpty && cleared <= 0 && ceiling <= 0) return messages;
      // تلات فلاتر على **القراءة**: المخفي («حذف عندي»)، اللي تحت
      // `cleared_seq` (مسح المحادثة)، واللي فوق `chats.seq` (رسايل
      // السيرفر مابقاش فيها — الكاش كان أقدم أو أكبر منه).
      return messages
          .where((m) =>
              !hidden.contains(m.id) &&
              m.seq > cleared &&
              (ceiling <= 0 || m.seq <= ceiling || m.localStatus != null))
          .toList();
    } catch (_) {
      return <ChatMessage>[];
    }
  }

  /// بصمة آخر لقطة: `revision` اللي اتكتبت معاها، وأعلى seq فيها، وعدد
  /// رسايلها. `null` يعني مفيش بصمة (كاش قديم أو محادثة متمسوحة).
  ///
  /// البصمة مش بديل عن اللقطة: اللي بيقراها لازم يتحقق من `revision` ومن
  /// إن اللقطة نفسها فيها رسايل ظاهرة، ولو حصل خلاف يرجع يقرا اللقطة
  /// ويتصرف زي الكود القديم.
  Future<({int revision, int maxSeq, int count})?> loadHint(
    String chatId,
  ) async {
    final key = _hintKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return null;
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final r = decoded['r'];
      final m = decoded['m'];
      final n = decoded['n'];
      if (r is! int || m is! int || n is! int) return null;
      if (r <= 0 || m <= 0 || n <= 0) return null;
      return (revision: r, maxSeq: m, count: n);
    } catch (_) {
      return null;
    }
  }

  /// معرّفات الرسايل المخفية عن صاحب الحساب في المحادثة دي.
  Future<Set<String>> loadHidden(String chatId) async {
    final key = _hiddenKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return <String>{};
      return _decodeHidden(prefs.getString(key));
    } catch (_) {
      return <String>{};
    }
  }

  /// أعلى `seq` اتعمل عليه «حذف عندي» في المحادثة (صفر = مفيش).
  ///
  /// القايمة بتقارنه بـ`chat.seq`: لو قدّره أو عدّاه، يبقى آخر رسالة في
  /// الصف مخفية، والمعاينة لازم تبقى اللي قبلها.
  Future<int> loadHiddenSeq(String chatId) async {
    final key = _hiddenSeqKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return 0;
      return prefs.getInt(key) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// بيسجّل رسايل اتخفت على السيرفر — بيتنادى بعد نجاح النداء بس.
  ///
  /// قبل النجاح مفيش تسجيل: لو السيرفر رفض (أو النت قطع)، الرسالة لسه
  /// موجودة عنده ولازم ترجع تبان، مش تفضل مخفية على الجهاز.
  Future<void> addHidden(String chatId, Iterable<String> ids) async {
    final fresh = ids.where((id) => id.isNotEmpty).toSet();
    if (fresh.isEmpty) return;
    final key = _hiddenKey(chatId);
    final scope = _scope;
    final purge = _purgeGeneration[chatId] ?? 0;
    final epoch = _globalPurge;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      if ((_purgeGeneration[chatId] ?? 0) != purge) return;
      if (_globalPurge != epoch) return;
      final all = _decodeHidden(prefs.getString(key))..addAll(fresh);
      final list = all.toList();
      final capped = list.length > maxHiddenPerChat
          ? list.sublist(list.length - maxHiddenPerChat)
          : list;
      await prefs.setString(key, jsonEncode(capped));
      await _rememberHiddenSeq(prefs, chatId, fresh);
    } catch (_) {
      // الكاش مش حرج: أسوأ حالة إن الرسالة ترجع في الفتحة الجاية.
    }
  }

  /// بيسجّل أعلى `seq` للرسايل اللي اتخفت دلوقتي.
  ///
  /// **لازم يتنادى قبل ما اللقطة تتكتب**: اللقطة بتتحفظ من المعروض،
  /// فالرسالة المخفية بتتشال منها بعد ثانيتين (أو عند قفل الشات). في
  /// اللحظة دي هي لسه على القرص، فبنقرا منها رقمها. لو ما لقيناهاش
  /// (حذف من فتحة قديمة، أو اللقطة اتكتبت الأول) منسجّلش حاجة — أسوأ
  /// حالة إن الصف يفضل زي ما هو، مش رقم غلط.
  Future<void> _rememberHiddenSeq(
    SharedPreferences prefs,
    String chatId,
    Set<String> ids,
  ) async {
    final raw = prefs.getString(_key(chatId));
    if (raw == null || raw.isEmpty) return;
    final seq = _maxSeqOfIds(raw, ids);
    if (seq <= 0) return;
    final key = _hiddenSeqKey(chatId);
    if (seq <= (prefs.getInt(key) ?? 0)) return;
    await prefs.setInt(key, seq);
  }

  /// أعلى `seq` بين الرسايل اللي معرّفاتها في [ids] جوه لقطة خام.
  ///
  /// قراءة مباشرة من الـJSON من غير تحويل لـ[ChatMessage]: الحفظ ده
  /// بيحصل في نص «حذف عندي»، ومش مستاهل نبني ٢٠٠ رسالة عشان رقم واحد.
  static int _maxSeqOfIds(String raw, Set<String> ids) {
    if (ids.isEmpty) return 0;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return 0;
      var max = 0;
      for (final item in decoded) {
        if (item is! Map) continue;
        final id = item['id'];
        if (id is! String || !ids.contains(id)) continue;
        final seq = item['seq'];
        if (seq is! num) continue;
        final value = seq.toInt();
        // أرقام محلية (لسه ما وصلتش السيرفر) مش رسايل اتخفت.
        if (value <= 0 || value >= localSeqFloor) continue;
        if (value > max) max = value;
      }
      return max;
    } catch (_) {
      return 0;
    }
  }

  /// بيسجّل «حذف عندي» لسه في مهلة التراجع (بيتكمّل في أول فتحة).
  Future<void> addPendingHide(String chatId, Iterable<String> ids) async {
    final fresh = ids.where((id) => id.isNotEmpty).toSet();
    if (fresh.isEmpty) return;
    final key = _pendingHideKey(chatId);
    final scope = _scope;
    final purge = _purgeGeneration[chatId] ?? 0;
    final epoch = _globalPurge;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      if ((_purgeGeneration[chatId] ?? 0) != purge) return;
      if (_globalPurge != epoch) return;
      final all = _decodeHidden(prefs.getString(key))..addAll(fresh);
      final list = all.toList();
      final capped = list.length > maxHiddenPerChat
          ? list.sublist(list.length - maxHiddenPerChat)
          : list;
      await prefs.setString(key, jsonEncode(capped));
      // هنا الرسالة المخفية لسه في اللقطة على القرص (المستني بيتحفظ مع
      // المعروض)، فده أوثق مكان لتسجيل رقمها.
      await _rememberHiddenSeq(prefs, chatId, fresh);
    } catch (_) {
      // التخزين مش حرج: أسوأ حالة إن الرسالة ترجع لو التطبيق اتقفل في
      // المهلة — وده اللي كان بيحصل دايمًا قبل كده.
    }
  }

  /// بيشيل معرّفات من المستني (اتنفذت، اتراجعت، أو السيرفر رفضها).
  Future<void> removePendingHide(String chatId, Iterable<String> ids) async {
    final gone = ids.where((id) => id.isNotEmpty).toSet();
    if (gone.isEmpty) return;
    final key = _pendingHideKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      final all = _decodeHidden(prefs.getString(key));
      if (all.isEmpty) return;
      final before = all.length;
      all.removeAll(gone);
      if (all.length == before) return;
      if (all.isEmpty) {
        await prefs.remove(key);
        return;
      }
      await prefs.setString(key, jsonEncode(all.toList()));
    } catch (_) {
      // زي فوق: مش حرج.
    }
  }

  /// «حذف عندي» مستني يتكمّل في المحادثة دي.
  Future<Set<String>> loadPendingHides(String chatId) async {
    final key = _pendingHideKey(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return <String>{};
      return _decodeHidden(prefs.getString(key));
    } catch (_) {
      return <String>{};
    }
  }

  Set<String> _decodeHidden(String? raw) {
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// النص الخام المحفوظ للمحادثة.
  ///
  /// ليه: شاشة المحادثة بتفكّ الكاش على أجزاء عشان أول فريم ما يستناش
  /// فك ٢٠٠ رسالة كاملة. القياس على ٢٠٠ رسالة: الفك الكامل كان بيحجز
  /// المين ثريد ٥٦٥–٦٥٥ مللي في مهمة واحدة. [load] بترجع الليستة كاملة
  /// زي ما هي، فالمسار القديم ما اتغيّرش.
  Future<String?> loadRaw(String chatId) async {
    final key = _key(chatId);
    final scope = _scope;
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return null;
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return raw;
    } catch (_) {
      return null;
    }
  }

  /// بيفك نص الكاش لليستة عناصر خام (من غير تحويل لرسايل).
  ///
  /// `null` معناها «مفيش كاش أو النص بايظ» — والشاشة ساعتها بترجع للمسار
  /// القديم بالظبط ([load])، فالفشل هنا مش سلوك جديد.
  static List<Object?>? decodeItems(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return List<Object?>.from(decoded);
    } catch (_) {
      return null;
    }
  }

  /// نفس [decodeItems] بس برّه الـUI thread لما النص يكبر.
  ///
  /// `jsonDecode` لنص ٨٥ ك.ب على الـUI thread بياكل جزء كبير من إطار
  /// ١٢٠Hz (٨.٣٣ms) قبل ما الفك المتدرّج يبدأ أصلًا. نفس عتبة [_decode]
  /// (٤٨ ك.ب) عشان السلوك يبقى متسق: تحتها الفك رخيص، فوقها isolate.
  static Future<List<Object?>?> decodeItemsAsync(String raw) {
    if (kIsWeb || raw.length <= inlineDecodeBytes || debugInlineDecode) {
      return Future<List<Object?>?>.value(decodeItems(raw));
    }
    return compute(decodeItems, raw);
  }

  /// تست: الفك المتزامن بدل الـisolate.
  ///
  /// `compute` بيرد على الـevent loop الحقيقي، والـ`testWidgets` بتمشي على
  /// ساعة وهمية — فالـfuture بيعلق في التست من غير ما يكون فيه أي عيب في
  /// الإنتاج. في التستات بنفك متزامن، والـisolate بيتغطّى في تست لوحده
  /// بـ`tester.runAsync`.
  @visibleForTesting
  static bool debugInlineDecode = runningUnderFlutterTest;

  /// بيحوّل عنصر خام واحد لرسالة. `null` لو العنصر مش بالشكل المتوقع —
  /// عنصر بايظ واحد ما يفشّلش باقي الكاش.
  static ChatMessage? decodeItem(Object? item) {
    if (item is! Map) return null;
    try {
      return ChatMessage.fromMap(Map<String, dynamic>.from(item));
    } catch (_) {
      return null;
    }
  }

  /// بترجّع `true` لو الرسايل اتكتبت فعلًا.
  ///
  /// الفشل مش استثناء: الكاش مش حرج، بس اللي بيعتمد عليه (حفظ الـrevision)
  /// لازم يعرف إن الرسايل ما اتخزّنتش — من غير كده الـrevision بيتكتب
  /// والمزامنة بتتخطّى رسايل مش موجودة على القرص.
  Future<bool> save(
    String chatId,
    List<ChatMessage> messages, {
    int revision = 0,
  }) {
    saveCalls++;
    final key = _key(chatId);
    final scope = _scope;
    final purge = _purgeGeneration[chatId] ?? 0;
    final int epoch = _globalPurge;
    final generation = (_startedGeneration[key] ?? 0) + 1;
    _startedGeneration[key] = generation;
    // الكتابة دي بتستنى اللي قبلها تخلص، فآخر لقطة بتوصل القرص هي آخر
    // لقطة اتطلب حفظها — إلا لو اللي قبلها واقف أكتر من [writeTimeout]:
    // ساعتها منصة ساكتة، والاستنى للأبد بيقفل الطابور.
    final pending = _writeQueue[key];
    final pendingSince = _writeStartedAt[key];
    // التعليق = كتابة شغّالة فعلًا عدّت السقف. مجرد وجود كتابة سابقة مش
    // تعليق: الطابور بيفضل فيه آخر future بعد ما يخلص، و`_writeStartedAt`
    // بتفضل مسجّلة. الفجوة بين حفظين متباعدين كانت بتتسجل «تعليق» برقم
    // كبير (ثواني) وهو وقت سكون المستخدم، مش زمن كتابة.
    final bool inFlight = _writeInFlight[key] != null;
    final int waited = pendingSince == null
        ? 0
        : WallClock.now().difference(pendingSince).inMilliseconds;
    final stuck = inFlight && waited > writeTimeout.inMilliseconds;
    if (stuck) {
      stalledWrites++;
      unawaited(PerfLog.record('cache_write_stalled', waited));
      unawaited(PerfLog.record('cache_write_stalled_msgs', messages.length));
    }
    final previous =
        (pending == null || stuck) ? Future<bool>.value(false) : pending;
    Future<bool> write() async {
      // البداية الحقيقية للتنفيذ — مش وقت الطابور. عليها بيتقاس التعليق.
      _writeStartedAt[key] = WallClock.now();
      _writeInFlight[key] = generation;
      try {
        return await _writeSnapshot(
          key: key,
          scope: scope,
          chatId: chatId,
          generation: generation,
          purge: purge,
          epoch: epoch,
          messages: messages,
          revision: revision,
        );
      } finally {
        // كتابة أحدث بدأت في النص: العلم بتاعها، ما نمسحهوش.
        if (_writeInFlight[key] == generation) {
          _writeInFlight.remove(key);
          _writeStartedAt.remove(key);
        }
      }
    }
    final queued = previous.then((_) => write(), onError: (Object _) => write());
    _writeQueue[key] = queued;
    return queued;
  }

  Future<bool> _writeSnapshot({
    required String key,
    required String scope,
    required String chatId,
    required int generation,
    required int purge,
    required int epoch,
    required List<ChatMessage> messages,
    required int revision,
  }) async {
    try {
      // لقطة أحدث اتكتبت خلاص: دورها فات.
      if ((_writtenGeneration[key] ?? 0) > generation) {
        _noteFailure('superseded');
        return false;
      }
      // المحادثة اتمسحت بعد ما الحفظ ده بدأ: ما نرجّعهاش.
      if ((_purgeGeneration[chatId] ?? 0) != purge) {
        _noteFailure('purged');
        return false;
      }
      // تسجيل خروج حصل بعد ما الحفظ ده بدأ: ما نكتبش لحساب مش موجود.
      if (_globalPurge != epoch) {
        _noteFailure('signed_out');
        return false;
      }
      final prefs = await debugPrefs();
      // المستخدم اتغير في نص الطلب: الكتابة دي بقت في المكان الغلط.
      if (scope != _scope) {
        _noteFailure('scope_changed');
        return false;
      }
      final trimmed = messages.length > maxPerChat
          ? messages.sublist(messages.length - maxPerChat)
          : messages;
      final raw = await _encode(trimmed);
      // فحص تاني بعد الـawait: المسح ممكن يكون حصل وهو بيفك الترميز.
      if (_globalPurge != epoch) {
        _noteFailure('signed_out');
        return false;
      }
      // ولقطة أحدث ممكن تكون اتكتبت وهو بيفك الترميز (كتابة معلّقة اتفوّضت
      // بالسقف فمشت متوازية). الفحص اللي فوق حصل قبل الـawait؛ من غيره
      // اللقطة الأقدم دي بترجع متأخرة وتمسح الأحدث من القرص.
      if ((_writtenGeneration[key] ?? 0) > generation) {
        _noteFailure('superseded');
        return false;
      }
      // نفس المحتوى موجود على القرص خلاص؟ مفيش داعي نكتبه تاني.
      //
      // `SharedPreferences` بيحتفظ بكل المفاتيح في ملف واحد وبيعيد كتابته
      // + fsync في كل `setString`، فالكتابة المتكررة بلقطة مش متغيّرة
      // بتكلّف إعادة كتابة الملف كله (كل محادثات الكاش) من غير أي فايدة.
      // مقارنة نص ٤٠–٨٠ ك.ب في الذاكرة أرخص بمراتب.
      if (prefs.getString(key) == raw) {
        _writtenGeneration[key] = generation;
        return true;
      }
      // **زمن الكتابة نفسها** وحجمها، مش عمر الطابور: `cache_write_stalled`
      // بيقيس من بداية تنفيذ الحفظ اللي قبله، لكنه بيقول «عدّى السقف» بس.
      // الرقمين دول بيقولوا الكتابة نفسها خدت قد إيه وعلى أنهي حجم — عشان
      // نفرّق «القرص بطيء» من «في حاجة واقفة».
      final Stopwatch writeWatch = Stopwatch()..start();
      final ok = await prefs.setString(key, raw);
      writeWatch.stop();
      if (writeWatch.elapsedMilliseconds >= 50) {
        unawaited(
          PerfLog.record('cache_write_ms', writeWatch.elapsedMilliseconds),
        );
        unawaited(PerfLog.record('cache_write_bytes', raw.length));
      }
      if (ok) {
        _writtenGeneration[key] = generation;
        lastWriteOkAt = WallClock.now();
      }
      if (!ok) {
        // التخزين ردّ `false`: مفيش استثناء، مفيش كتابة.
        _noteFailure('storage_rejected');
        return false;
      }
      // البصمة بتتكتب مع اللقطة، بنفس الـrevision اللي الحفظ ده بيحمله:
      // القراءة بعدين بتتأكد إن الاتنين لسه متطابقين قبل ما تعتمد عليها.
      // البصمة تحسين مش بيانات: فشلها ما يفشّلش الحفظ (لو فشّل، الـrevision
      // بيتكتب والفتحة الجاية بتمشي على مسار الكود القديم).
      try {
        final hintKey = _hintKey(chatId);
        if (revision <= 0) {
          // `remove` على مفتاح مش موجود برضه بيعيد كتابة الملف.
          if (prefs.getString(hintKey) != null) {
            await prefs.remove(hintKey);
          }
        } else {
          var maxSeq = 0;
          for (final m in trimmed) {
            if (m.seq > maxSeq) maxSeq = m.seq;
          }
          final String hint = jsonEncode(<String, int>{
            'r': revision,
            'm': maxSeq,
            'n': trimmed.length,
          });
          // البصمة بتتغيّر مع كل revision، لكن لقطات كتير متتالية على نفس
          // الـrevision بتحصل (كتابة، إيصال، إخفاء) — كل واحدة كانت بتعيد
          // كتابة الملف كله.
          if (prefs.getString(hintKey) != hint) {
            await prefs.setString(hintKey, hint);
          }
        }
      } catch (_) {
        // الكاش شغال من غير بصمة.
      }
      return true;
    } catch (e) {
      // النوع بيفرق: `TypeError`/`FormatException` معناها إن البيانات نفسها
      // مش قابلة للترميز، وغيرها معناها إن التخزين نفسه رفض.
      _noteFailure(
        e is TypeError
            ? 'type_error'
            : e is FormatException
                ? 'format_error'
                : 'storage_error',
      );
      return false;
    }
  }

  /// أعلى revision محفوظ للمحادثة — بيتبعت لـ watchMessages عشان
  /// السحب يبدأ من بعده بدل ما يعيد تنزيل كل حاجة من الأول.
  Future<int> loadRevision(String chatId) async {
    try {
      final key = _revKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return 0;
      return prefs.getInt(key) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// آخر `cleared_seq` محفوظ للمحادثة (صفر = مفيش مسح معروف).
  Future<int> loadClearedSeq(String chatId) async {
    try {
      final key = _clearedKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return 0;
      return prefs.getInt(key) ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// بيثبّت `cleared_seq` (بيزيد بس: مسح بيرفع الرقم، ومفيش رجوع لتحت).
  Future<void> saveClearedSeq(String chatId, int seq) async {
    if (seq <= 0) return;
    final purge = _purgeGeneration[chatId] ?? 0;
    try {
      final key = _clearedKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      if ((_purgeGeneration[chatId] ?? 0) != purge) return;
      final current = prefs.getInt(key) ?? 0;
      if (seq <= current) return;
      await prefs.setInt(key, seq);
    } catch (_) {
      // مش حرج: أسوأ حالة إن رسايل ممسوحة تبان لحد ما السيرفر يفلترها.
    }
  }

  Future<void> saveRevision(String chatId, int revision) async {
    if (revision <= 0) return;
    final purge = _purgeGeneration[chatId] ?? 0;
    try {
      final key = _revKey(chatId);
      final scope = _scope;
      final prefs = await debugPrefs();
      if (scope != _scope) return;
      if ((_purgeGeneration[chatId] ?? 0) != purge) return;
      final current = prefs.getInt(key) ?? 0;
      if (revision <= current) return;
      await prefs.setInt(key, revision);
    } catch (_) {
      // الكاش مش حرج — أسوأ حالة إننا نسحب صفحة زيادة
    }
  }

  /// سقف حجم النص اللي بنفكه على الـUI isolate مباشرة.
  ///
  /// ٤٨ كيلوبايت ≈ ٣٠–٤٠ رسالة نصية. فوق كده الفك بيتحوّل لـisolate
  /// (نفس اللي `ChatListCache` بيعمله مع قايمة المحادثات).
  static const int inlineDecodeBytes = 48 * 1024;

  Future<List<ChatMessage>> _decode(
    String raw,
    Set<String> keep,
    bool dropExpired,
  ) async {
    // الويب مفيش isolate حقيقي فيه (compute بيشتغل على طول)، والسقف
    // بيمنع دفع تمن spawn في شات صغير.
    if (kIsWeb || raw.length <= inlineDecodeBytes) {
      return _decodeMessages(raw, keep, dropExpired);
    }
    return compute(_decodeMessagesKeep, <Object>[raw, keep, dropExpired]);
  }

  Future<String> _encode(List<ChatMessage> messages) async {
    if (kIsWeb || messages.length <= 40) return _encodeMessages(messages);
    return compute(_encodeMessages, messages);
  }

  Future<void> clear(String chatId) async {
    final key = _key(chatId);
    final revKey = _revKey(chatId);
    final hiddenKey = _hiddenKey(chatId);
    final hiddenSeqKey = _hiddenSeqKey(chatId);
    final hintKey = _hintKey(chatId);
    final pendingKey = _pendingHideKey(chatId);
    final clearedKey = _clearedKey(chatId);
    final scope = _scope;
    // المسح بياخد رقم جديد: أي حفظ بدأ قبله وما كتبش لسه بيتلغي، وإلا
    // رسايل محادثة خرجت منها (أو حساب اتسجّل خروجه) بترجع للقرص بعد المسح.
    _purgeGeneration[chatId] = (_purgeGeneration[chatId] ?? 0) + 1;
    final previous = _writeQueue[key] ?? Future<bool>.value(false);
    final queued = previous.then(
      (_) => _removeKeys(key, revKey, hiddenKey, hiddenSeqKey, hintKey,
          pendingKey, clearedKey, scope),
      onError: (Object _) => _removeKeys(key, revKey, hiddenKey, hiddenSeqKey,
          hintKey, pendingKey, clearedKey, scope),
    );
    _writeQueue[key] = queued;
    try {
      await queued;
    } catch (_) {
      // المسح فشل (تخزين مش متاح): مفيش حاجة في اليد، وده مش سبب يفشّل
      // اللي بينادي (تسجيل خروج، حذف محادثة).
    }
  }

  Future<bool> _removeKeys(
    String key,
    String revKey,
    String hiddenKey,
    String hiddenSeqKey,
    String hintKey,
    String pendingKey,
    String clearedKey,
    String scope,
  ) async {
    try {
      final prefs = await debugPrefs();
      if (scope != _scope) return false;
      await prefs.remove(key);
      await prefs.remove(revKey);
      await prefs.remove(hiddenKey);
      await prefs.remove(hiddenSeqKey);
      await prefs.remove(hintKey);
      await prefs.remove(pendingKey);
      await prefs.remove(clearedKey);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// وقت تسجيل الخروج: كل كاش كل المستخدمين على الجهاز ده بيتشال.
  static Future<void> clearAllUsers() async {
    // قبل أي مسح: بنقفل أي حفظ معلّق بدأ قبل الخروج.
    _globalPurge++;
    try {
      final prefs = await debugPrefs();
      final keys = prefs
          .getKeys()
          // `hidden_v1_` كمان: من غيرها معرّفات اللي اتخفت بتفضل على
          // الجهاز بعد تسجيل الخروج وحذف الحساب.
          .where((k) =>
              k.startsWith('msgs_v2_') ||
              k.startsWith('rev_v1_') ||
              k.startsWith('hidden_v1_') ||
              k.startsWith('hseq_v1_') ||
              k.startsWith('hint_v1_'))
          .toList();
      for (final key in keys) {
        await prefs.remove(key);
      }
    } catch (_) {
      // مفيش حاجة تتشال
    }
  }
}

/// فك كاش الرسايل — ممكن يتنفّذ على isolate تاني.
///
/// دالة top-level (مش closure) عشان تتبعت لـ`compute`، ومفيش فيها أي
/// اعتماد على الحالة: النص بيدخل، الليستة بتطلع.
List<ChatMessage> _decodeMessages(String raw,
    [Set<String> keep = const <String>{}, bool dropExpired = true]) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <ChatMessage>[];
    final list = <ChatMessage>[];
    for (final item in decoded) {
      if (item is Map) {
        list.add(ChatMessage.fromMap(Map<String, dynamic>.from(item)));
      }
    }
    list.sort((a, b) => a.seq.compareTo(b.seq));
    // رسائل المحادثة المختفية اللي عدّى وقتها ما تظهرش حتى من الكاش:
    // السيرفر مسحها أصلًا، وظهورها من الجهاز معناه إن جهاز كان offline
    // وقت الانتهاء.
    final now = WallClock.now();
    // [keep] بتوصل من اللي بيقرا الكاش (الشاشة عارفة المحفوظين). من
    // غيرها أي رسالة عدّى وقتها بتتشال — والكاش مش بيعرف النجمة لوحده.
    if (dropExpired) {
      list.removeWhere((m) => m.isExpiredAt(now) && !keep.contains(m.id));
    }
    return list;
  } catch (_) {
    return <ChatMessage>[];
  }
}

/// نفس [_decodeMessages] بس بتاخد الليستة كـpayload واحد لـ`compute`
/// (isolate بياخد باراميتر واحد).
List<ChatMessage> _decodeMessagesKeep(List<Object> args) => _decodeMessages(
      args[0] as String,
      (args[1] as Set<Object?>).cast<String>().toSet(),
      args.length > 2 ? args[2] as bool : true,
    );

/// ترميز كاش الرسايل — ممكن يتنفّذ على isolate تاني.
String _encodeMessages(List<ChatMessage> messages) =>
    jsonEncode(messages.map((m) => m.toLocalJson()).toList());
