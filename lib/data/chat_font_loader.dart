import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../theme/design_tokens.dart';
import 'perf_log.dart';
import 'chat_font_loader_io.dart'
    if (dart.library.js_interop) 'chat_font_loader_web.dart';

/// تحميل خط شاشة المحادثة وقت التشغيل بدل وقت الإقلاع.
///
/// **المشكلة اللي بيحلها:** عيلة خط معلَنة في `pubspec.yaml` تحت `fonts:`
/// بتدخل `FontManifest`، والمحرك بيحمّل كل عيلة فيه مع أول فريم. خط الشات
/// (`NotoNaskhArabic`، 159KB) كان جزء من المسار الحرج للإقلاع على الويب:
/// اتقاس 7492→8328ms بعد ما الباندل نفسه خلص.
///
/// **الحل:** الملف مشحون كـasset عادي (مش عيلة)، وبيتحمّل هنا بـ
/// [FontLoader] بعد أول إطار. النداء بيبدأ من شاشة القايمة (أول شاشة بعد
/// الدخول) وبيخلص قبل ما حد يفتح محادثة عمليًا، فأول فقاعة بتترسم بالخط
/// الصح من أول فريم — مش بخط بديل وبعدين تنط.
///
/// **ليه مش بنحمّله لحظة فتح الشات:** الشات بيبني أول فقاعة في نفس الفريم
/// اللي بيتفتح فيه، فانتظار الخط ساعتها معناه إما شاشة فاضية أو فقاعة
/// بخط بديل تتغيّر بعد جزء من الثانية. الاتنين أسوأ من 159KB بتتنزّل
/// وانت في القايمة.
abstract final class ChatFontLoader {
  static Future<void>? _loading;
  static bool _loaded = false;

  /// تست: بديل لتحميل الملف الحقيقي.
  @visibleForTesting
  static Future<void> Function()? debugLoad;

  /// تست: إرجاع الحالة لحالتها الأولى.
  @visibleForTesting
  static void debugReset() {
    _loading = null;
    _loaded = false;
    _attempts = 0;
    _gaveUp = false;
    debugLoadTimeout = loadTimeout;
    debugLoad = null;
  }

  /// عدد محاولات التحميل قبل ما نبطل نحاول.
  ///
  /// فشل التحميل ما ينفعش يبقى عقوبة دايمة: من غير السقف ده، لو الـasset
  /// ناقص أو تالف، كل `readyForChat` بتعيد المحاولة وتستنى [openWaitLimit]
  /// (١٢٠٠ms) من جديد — يعني المستخدم بيدفع تمن الخط في **وش كل فتح**
  /// للأبد، وده أسوأ من إن الشات يفتح بخط الواجهة. الفتح أهم من الخط.
  static const int maxAttempts = 2;
  static int _attempts = 0;
  static bool _gaveUp = false;

  /// سقف التحميل الواحد. تحميل بيتعلّق أكتر من كده بيتحسب محاولة فاشلة.
  static const Duration loadTimeout = Duration(seconds: 5); // design-lint: ok (مهلة، مش حركة)

  /// تست: نفس السقف بقيمة أسرع (التست مش هيستنى ٥ ثواني مرتين).
  @visibleForTesting
  static Duration debugLoadTimeout = loadTimeout;

  /// الخط مش موجود خلاص (فشل مرتين)؟ الفتح ما بيحاولش تاني.
  static bool get gaveUp => _gaveUp;

  /// الخط جاهز للرسم؟
  static bool get isLoaded => _loaded;

  /// سقف انتظار الفتح. الشات مش هيقف أطول من كده عشان خط.
  static const Duration openWaitLimit = Duration(milliseconds: 1200); // design-lint: ok (مهلة، مش حركة)

  /// نسخة آمنة تستخدمها مسارات فتح الشات.
  ///
  /// - الخط جاهز؟ بترجع فورًا (الحالة العادية).
  /// - لسه بيتحمّل؟ بترجع **نفس** الـfuture المشترك، فمفيش تحميل تاني.
  /// - فشل أو طال أكتر من [limit]؟ الفتح بيكمل بخط الواجهة زي ما كان،
  ///   من غير أي خطأ ومن غير ما نمنع المستخدم من دخول الشات.
  static Future<void> readyForChat({Duration limit = openWaitLimit}) async {
    // جاهز أو فشل خلاص: مفيش انتظار خالص.
    if (_loaded || _gaveUp) return;
    final Stopwatch wait = Stopwatch()..start();
    try {
      await ensureLoaded().timeout(limit);
    } catch (_) {
      // فشل التحميل أو المهلة: مفيش خط، بس الشات بيفتح.
    } finally {
      // قياس على الجهاز: كام مللي فتح الشات استنى الخط. أي رقم هنا معناه
      // إن التحميل ما كانش خلّص قبل الفتح — والخط ده هو التكلفة الثابتة
      // اللي مش بتتغيّر مع عدد الرسايل.
      if (wait.elapsedMilliseconds >= 4) {
        unawaited(PerfLog.record('chat_font_wait', wait.elapsedMilliseconds));
      }
    }
  }

  /// بداية الإقلاع: بيبدأ التحميل بعد أول فريم.
  ///
  /// قبل كده كان أول نداء من شاشة القايمة (بعد الدخول) — يعني المستخدم
  /// اللي بيفتح محادثة بسرعة كان بيدفع تمن الخط في وش الفتح (سقف
  /// [openWaitLimit]). الإقلاع بيسبق القايمة بثواني، فالخط بيبقى جاهز
  /// قبلها.
  ///
  /// **بعد أول فريم مش قبله**: قراءة ١٥٩ ك.ب وفك ترميزها على الـisolate
  /// الرئيسي في نفس نافذة أول فريم بيسابق الإقلاع على جهاز ضعيف — وده
  /// بالظبط اللي الملف ده موجود عشان يتجنّبه.
  static void kickAtBoot() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // الفشل بيتعالج في [readyForChat]؛ هنا ما ينفعش يطلع كخطأ غير ملتقط.
      unawaited(ensureLoaded().catchError((Object _) {}));
    });
  }

  /// بيحمّل الخط مرة واحدة. النداءات المتكررة بترجع نفس الـfuture.
  static Future<void> ensureLoaded() {
    if (_loaded || _gaveUp) return Future<void>.value();
    // تست: تحميل تحت السيطرة (نجاح/فشل/تعليق) من غير ملف حقيقي.
    final Future<void> Function()? debug = debugLoad;
    if (debug != null) return _loading ??= _guard(debug);
    // الاختبارات بتحمّل الخط بنفسها؛ التحميل هنا بيسيب إعادة تخطيط معلّقة
    // بعد ما الشجرة تتشال (شوف `chat_font_loader_io.dart`).
    if (runningUnderFlutterTest) return Future<void>.value();
    return _loading ??= _guard(_load);
  }

  /// بيلفّ التحميل: أي فشل **أو تعليق** بيعدّ محاولة، وبعد [maxAttempts]
  /// بنبطّل نحاول.
  ///
  /// الفتح أهم من الخط: محاولة فاشلة معناها انتظار السقف في وش الفتح،
  /// فمينفعش تتكرر للأبد. و**التعليق فشل**: تحميل ما بيرميش خطأ بيسيب
  /// `_loading` مش null للأبد، فكل فتح بيدفع السقف من غير ما `_attempts`
  /// تتحرك. السقف [loadTimeout] بيحوّل التعليق لفشل محسوب.
  static Future<void> _guard(Future<void> Function() load) async {
    try {
      await load().timeout(debugLoadTimeout);
    } catch (_) {
      _attempts++;
      if (_attempts >= maxAttempts) _gaveUp = true;
      _loading = null;
      rethrow;
    }
  }

  static Future<void> _load() async {
    final FontLoader loader = FontLoader(AppFonts.chatFamily);
    loader.addFont(
      rootBundle.load('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf'),
    );
    await loader.load();
    _loaded = true;
    // قياس: امتى الخط بقى جاهز من بداية التشغيل.
    unawaited(PerfLog.mark('chat_font_ready'));
  }
}
