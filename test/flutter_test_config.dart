import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/app_settings.dart';

import 'permission_channel_mock.dart';
import 'record_channel_mock.dart';

/// بيشتغل قبل كل اختبار في المشروع.
///
/// وبيقفل تجميع كتابة عدّاد الشبكة (شوف تحت في `testExecutable`).
///
/// اللقطات كانت بتترسم بمربعات فاضية: الثيم بيطلب عيلة الخط المشحونة
/// (`Cairo`) واختبارات اللقطات كانت بتحمّل عيلة تانية، فالنص كله كان
/// بيتحول لصناديق — يعني الـgoldens كانت بتقارن فراغ بفراغ وتنجح من غير
/// ما تختبر شكل. هنا بنحمّل نفس الخطوط اللي التطبيق بيشحنها، بنفس الأسماء،
/// فالصور بتبقى شكل التطبيق الحقيقي.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // تجميع كتابة عدّاد الشبكة بيتقفل في التستات: المؤقت المعلّق بيكسر
  // `!timersPending` في أي تست بينزّل صورة، والتجميع تحسين أداء على القرص
  // مش سلوك بنقيسه.
  AppSettings.batchNetworkFlush = false;
  TestWidgetsFlutterBinding.ensureInitialized();
  // تحميل الخطوط بيقرا من القرص بـ`dart:io`، والويب ماعندوش ملفات ولا
  // `Platform` — من غير الحماية دي كل تست ويب بيفشل في التحميل بـ
  // `Unsupported operation: _Namespace` قبل ما أي تست يبدأ، يعني
  // `flutter test --platform chrome` كان قافل بالكامل على الريبو.
  if (!kIsWeb) await _loadAppFonts();
  // شاشة المحادثة بتبني مسجّل الصوت وبلجنه مش موجود في بيئة الاختبار.
  mockRecordChannel(inTest: false);
  // قناة الأذونات: من غيرها مؤقت ٩٠ ثانية بيفضل معلّق وكل تست شاشة قايمة
  // بيفشل بـ«A Timer is still pending».
  mockPermissionChannel();
  await testMain();
}

Future<void> _loadAppFonts() async {
  await _load('Cairo', <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]);
  // خط نص الرسايل في الشات (بعد اختيار المستخدم): ثلاث أوزان.
  await _load('NotoSansArabic', <String>[
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf',
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Medium.ttf',
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Bold.ttf',
  ]);
  // الخط القديم (Naskh) لسه مشحون في assets للرجوع بس.
  await _load('NotoNaskhArabic', <String>[
    'assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf',
  ]);
  await _load('MaterialIcons', <String>[
    '$_sdkFonts/MaterialIcons-Regular.otf',
  ]);
  // الخط الافتراضي في بيئة الاختبار بيرسم مربعات لأي نص من غير عيلة؛
  // تحميل Cairo تحته بيخلّي أي نص من برّه الثيم (AppBar قديم، Tooltip)
  // يتقري.
  await _load('FlutterTest', <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
  ]);
}

Future<void> _load(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var any = false;
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
    any = true;
  }
  if (any) await loader.load();
}

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}
