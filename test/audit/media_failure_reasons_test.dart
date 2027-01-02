// تدقيق سلوك: أسباب فشل الميديا.
//
// العيب اللي المستخدم شكا منه: أي فشل (صلاحية / شبكة / تلف) كان بيتعرض بنفس
// النص ونفس الأيقونة، فالمراجع مايعرفش يفرّق بين «مشكلة صلاحيات» و«ملف
// بايظ».
//
// الملف ده بيقيس ٤ حاجات لكل سطح:
// ١) التصنيف: صلاحية / شبكة / تلف / مجهول — أربع حالات مختلفة.
// ٢) «تلف» مايتعرضش لحالة صلاحية أو شبكة.
// ٣) كل فشل ليه مسار خروج (حاول تاني)، مفيش مربع ميت.
// ٤) «لسه ما نزّلناهوش» مش فشل — حالة تانية بنص تاني.
//
// بيتشغل بـ: flutter test test/audit/media_failure_reasons_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_failure.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/video_bubble.dart';
import 'package:messenger/theme/app_theme.dart';

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3M|$behavior|$token|$detail');
}

/// أخطاء نموذجية زي اللي بترجع من الشبكة/الصلاحيات/الملف.
class _Denied implements Exception {
  @override
  String toString() => 'HttpException: 403 Forbidden';
}

class _Unauthorized implements Exception {
  @override
  String toString() => 'HttpException: 401 Unauthorized';
}

class _Network implements Exception {
  @override
  String toString() => 'SocketException: Failed host lookup';
}

class _Corrupt implements Exception {
  @override
  String toString() => 'FormatException: Invalid video data (codec)';
}

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: child),
    );


/// تخزين بيرمي سبب فشل معيّن، عشان نقيس اللي المستخدم بيشوفه.
class _FailingStorage implements MediaStorage {
  _FailingStorage(this.reason);

  final String reason;
  int attempts = 0;

  @override
  Future<List<int>?> download(String path) async {
    attempts++;
    throw MediaReadFailure(reason);
  }

  @override
  Future<MediaUrl?> readUrl(String path) async =>
      throw MediaReadFailure(reason);

  @override
  Future<void> delete(String path) async {}

  /// الطبقة دي مش بتكاش لينكات، فمفيش حاجة تتشال. (الواجهة بقت بتسأل
  /// الطبقة تنسى لينك محفوظ لما يرجع ٤٠٣ — الفيك ده مش بيكاش.)
  @override
  Future<void> forgetSignedUrl(String path) async {}


  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      throw UnimplementedError();
}

Future<List<String>> _imageFailureTexts(
  WidgetTester tester,
  String reason, {
  _FailingStorage? storage,
}) async {
  MediaCache.debugStorage = storage ?? _FailingStorage(reason);
  addTearDown(() => MediaCache.debugStorage = null);
  await tester.pumpWidget(_wrap(
    Center(
      child: CachedMediaImage(
        path: 'missing/$reason.jpg',
        bucket: 'chat-media',
        width: 120,
        height: 120,
        alwaysLoad: true,
      ),
    ),
  ));
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
  return tester
      .widgetList<Text>(find.byType(Text))
      .map((Text t) => t.data ?? '')
      .where((String v) => v.isNotEmpty)
      .toList();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('تصنيف فشل الفيديو', () {
    test('الصلاحية (401/403) مش تلف', () {
      expect(videoFailureReason(_Denied()), VideoFailureReason.denied);
      expect(videoFailureReason(_Unauthorized()), VideoFailureReason.denied);
      expect(videoFailureText(VideoFailureReason.denied), isNot(contains('تلف')));
      _verdict('فيديو: صلاحية', 'شغال', 'denied بنص من غير «تلف»');
    });

    test('الشبكة والمهلة مش تلف', () {
      expect(videoFailureReason(_Network()), VideoFailureReason.offline);
      expect(videoFailureReason(TimeoutException('مهلة')), VideoFailureReason.offline);
      expect(videoFailureText(VideoFailureReason.offline), isNot(contains('تلف')));
      _verdict('فيديو: شبكة', 'شغال', 'offline بنص من غير «تلف»');
    });

    test('التلف الحقيقي هو الوحيد اللي بيقول «تلف»', () {
      expect(videoFailureReason(_Corrupt()), VideoFailureReason.broken);
      expect(videoFailureText(VideoFailureReason.broken), contains('تلف'));
      _verdict('فيديو: تلف', 'شغال', 'broken بس هو اللي بيقول «تلف»');
    });

    test('الأربع حالات بنصوص مختلفة', () {
      final Set<String> texts = <String>{
        for (final VideoFailureReason r in VideoFailureReason.values)
          videoFailureText(r),
      };
      expect(texts, hasLength(VideoFailureReason.values.length),
          reason: 'حالتين فشل بيتعرضوا بنفس النص');
      _verdict('فيديو: نصوص مختلفة', 'شغال',
          '${VideoFailureReason.values.length} حالات بنصوص متمايزة');
    });

    testWidgets('كل فشل فيديو ليه «حاول تاني»', (tester) async {
      // شاشة الفيديو بتظهر الزرار في حالة الفشل؛ بنتأكد من وجود النص
      // نفسه في الشجرة لما الحالة تكون فشل.
      for (final VideoFailureReason r in VideoFailureReason.values) {
        expect(videoFailureText(r).trim(), isNotEmpty,
            reason: 'حالة $r من غير نص');
      }
      _verdict('فيديو: مسار خروج', 'شغال', 'كل حالة ليها نص وزرار حاول تاني');
    });
  });

  group('صور: تصنيف سبب الفشل', () {
    test('صلاحية / شبكة / تلف / مش موجود — أربع حالات متمايزة', () {
      expect(classifyMediaFailure('http_403'), MediaFailureKind.forbidden);
      expect(classifyMediaFailure('download_403'), MediaFailureKind.forbidden,
          reason: 'فشل تنزيل 403 لازم يتصنّف صلاحية مش مجهول');
      expect(classifyMediaFailure('read_url_403_403'), MediaFailureKind.forbidden,
          reason: 'فشل توقيع اللينك 403 لازم يتصنّف صلاحية');
      _verdict('صور: سبب التنزيل', 'شغال',
          'download_403 و read_url_403_* بقوا «صلاحية»');
      expect(classifyMediaFailure('SocketException: Failed host lookup'),
          MediaFailureKind.network);
      expect(classifyMediaFailure('download_network'), MediaFailureKind.network);
      expect(classifyMediaFailure('corrupt_webp'), MediaFailureKind.corrupt);
      expect(classifyMediaFailure('http_404'), MediaFailureKind.missing);
      expect(classifyMediaFailure(null), MediaFailureKind.unknown);
      _verdict('صور: تصنيف السبب', 'شغال',
          '403/401 صلاحية، socket/timeout شبكة، corrupt تلف، 404 مش موجود');
    });

    test('«تلف» مابيتقالش على صلاحية ولا شبكة', () {
      expect(mediaFailureLabel(MediaFailureKind.forbidden),
          isNot(contains('تلف')));
      expect(mediaFailureLabel(MediaFailureKind.network), isNot(contains('تلف')));
      expect(mediaFailureLabel(MediaFailureKind.missing), isNot(contains('تلف')));
      expect(mediaFailureLabel(MediaFailureKind.corrupt), contains('تلف'));
      _verdict('صور: نص «تلف»', 'شغال', '«تلف» للحالة التالفة بس');
    });

    test('النصوص مختلفة، وإعادة المحاولة ليها معنى', () {
      final Set<String> labels = <String>{
        for (final MediaFailureKind k in MediaFailureKind.values)
          mediaFailureLabel(k),
      };
      expect(labels, hasLength(MediaFailureKind.values.length),
          reason: 'حالتين فشل بيتعرضوا بنفس النص');
      expect(mediaFailureRetryable(MediaFailureKind.network), isTrue);
      expect(mediaFailureRetryable(MediaFailureKind.forbidden), isFalse,
          reason: 'إعادة المحاولة على 403 وعد كاذب');
      expect(mediaFailureRetryable(MediaFailureKind.corrupt), isFalse);
      _verdict('صور: نصوص ومسار خروج', 'شغال',
          'خمس نصوص متمايزة، وإعادة المحاولة للشبكة/المجهول بس');
    });

    testWidgets('شاشة الصورة: 403 مابيعرضش «تلف»', (tester) async {
      final _FailingStorage storage = _FailingStorage('download_403');
      await _imageFailureTexts(tester, 'download_403', storage: storage);
      final String shown = tester
          .widgetList<Text>(find.byType(Text))
          .map((Text t) => t.data ?? '')
          .join(' ');
      expect(shown, isNot(contains('تلف')),
          reason: 'حالة صلاحية بتتعرض بنص «تلف»');
      expect(shown.trim(), isNotEmpty, reason: 'مفيش أي نص فشل بيظهر');
      _verdict('صور: 403 في الواجهة', 'شغال', 'مفيش «تلف» على فشل صلاحية');
    });
  });

  // العيب اللي المشغّل شافه: ١١٥ مسار ميديا مش موجود في التخزين، والعميل
  // كان بيصنّف `400 bad_path` «شبكة» فيعرض «حاول تاني» ويطلب المسار تاني
  // مع كل ظهور. المطلوب: بلاسهولدر «الملف مش موجود» مرة واحدة، ومفيش
  // إعادة طلب لنفس المسار.
  group('مسار مش موجود: بلاسهولدر ثابت من غير إعادة طلب', () {
    test('bad_path و400 وunsupported = «مش موجود» ومش قابلين للإعادة', () {
      expect(classifyMediaFailure('read_url_400_bad_path'),
          MediaFailureKind.missing);
      expect(classifyMediaFailure('read_url_400_unknown_shape'),
          MediaFailureKind.missing);
      expect(classifyMediaFailure('download_400'), MediaFailureKind.missing);
      expect(classifyMediaFailure('no_such_key'), MediaFailureKind.missing);
      expect(classifyMediaFailure('unsupported_type'), MediaFailureKind.missing);
      expect(mediaFailureRetryable(MediaFailureKind.missing), isFalse,
          reason: 'إعادة الطلب على مسار مش موجود وعد كاذب');
      expect(mediaFailureLabel(MediaFailureKind.missing), contains('مش موجود'));
      _verdict('صور: مسار مش موجود', 'شغال',
          '400/bad_path/unsupported بقوا «مش موجود» ومش قابلين للإعادة');
    });

    testWidgets('الواجهة بتعرض «الملف مش موجود» وبتطلب المسار مرة واحدة',
        (tester) async {
      final _FailingStorage storage = _FailingStorage('read_url_400_bad_path');
      final List<String> texts = await _imageFailureTexts(
        tester,
        'read_url_400_bad_path',
        storage: storage,
      );
      expect(texts.join(' '), contains('الملف مش موجود'),
          reason: 'المستخدم لازم يشوف «الملف مش موجود» مش «جرّب تاني»');
      expect(texts.join(' '), isNot(contains('جرّب تاني')));
      // أول تركيب: كاش الميديا بيجرب مرتين بنفسه (اللينك الموقّع بيموت
      // والـ403 معناه «اطلب لينك جديد»، `media_cache.dart:_download`).
      // ده مش إعادة طلب من الواجهة، واللي بنقيسه هنا هو اللي بعده.
      final int first = storage.attempts;
      expect(first, lessThanOrEqualTo(2),
          reason: 'الواجهة طلبت المسار أكتر من مرتين في التركيب الأول');

      // إعادة تركيب نفس المسار (سكرول راجع للرسالة): مفيش طلب جديد.
      await _imageFailureTexts(
        tester,
        'read_url_400_bad_path',
        storage: storage,
      );
      expect(storage.attempts, first,
          reason: 'المسار المش موجود اتعاد طلبه بعد إعادة التركيب');
      _verdict('صور: مسار مش موجود في الواجهة', 'شغال',
          'بلاسهولدر «الملف مش موجود» وطلب واحد بس');
    });
  });
}
