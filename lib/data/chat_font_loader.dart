import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../theme/design_tokens.dart';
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
    debugLoad = null;
  }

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
    if (_loaded) return;
    try {
      await ensureLoaded().timeout(limit);
    } catch (_) {
      // فشل التحميل أو المهلة: مفيش خط، بس الشات بيفتح.
    }
  }

  /// بيحمّل الخط مرة واحدة. النداءات المتكررة بترجع نفس الـfuture.
  static Future<void> ensureLoaded() {
    if (_loaded) return Future<void>.value();
    // تست: تحميل تحت السيطرة (نجاح/فشل/تعليق) من غير ملف حقيقي.
    final Future<void> Function()? debug = debugLoad;
    if (debug != null) return _loading ??= debug();
    // الاختبارات بتحمّل الخط بنفسها؛ التحميل هنا بيسيب إعادة تخطيط معلّقة
    // بعد ما الشجرة تتشال (شوف `chat_font_loader_io.dart`).
    if (runningUnderFlutterTest) return Future<void>.value();
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    try {
      final FontLoader loader = FontLoader(AppFonts.chatFamily);
      loader.addFont(rootBundle.load('assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf'));
      await loader.load();
      _loaded = true;
    } catch (_) {
      // فشل التحميل مش معناه شات مكسور: النص بيرجع لخط الواجهة (Cairo)
      // وبيفضل مقروء. بنسيب `_loading` مش متسجّل عشان محاولة تانية تنفع.
      _loading = null;
    }
  }
}
