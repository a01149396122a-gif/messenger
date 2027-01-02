import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_service.dart';

/// المايك في المكالمات: يتقفل في كل مسارات النهاية، ومفيش مؤقت بيفضل شغال.
///
/// البلجن اللي بيعمل الاتصال والمايك (WebRTC) مش بيتولد في بيئة تست، فمفيش
/// طريقة نمسك تراك صوت حقيقي هنا. اللي بنقيسه — وهو اللي بيكشف العيوب
/// الحقيقية — حاجتين:
///   ١) المسار: كل نهاية مكالمة بتمر على [_releasePeer] (إغلاق الاتصال،
///      إيقاف التركات، إرجاع جلسة الصوت). قبل الإصلاح `stopListening`
///      (الخروج من الحساب وسط مكالمة) مكانش بيمر عليها خالص.
///   ٢) الملكية: كل مؤقت وكل اشتراك في الخدمة مذكور في دالة الإلغاء بتاعته.
///      `_reset` كانت بتعدّد المؤقتات بإيديها ونسيت `_mediaChoiceTimer`.
void main() {
  const String servicePath = 'lib/features/calls/call_service.dart';

  /// جسم دالة من الملف المصدري: من `اسم الدالة` لحد القوس اللي بيقفلها.
  String bodyOf(String source, String signature) {
    final int start = source.indexOf(signature);
    expect(start, greaterThan(-1), reason: 'مفيش دالة اسمها $signature');
    final int end = source.indexOf('\n  }\n', start);
    expect(end, greaterThan(start), reason: 'جسم $signature مش مقفول');
    return source.substring(start, end);
  }

  group('ملكية المؤقتات والاشتراكات', () {
    late String source;

    setUpAll(() {
      source = File(servicePath).readAsStringSync();
    });

    test('كل مؤقت في الخدمة بيتقفل في واحدة من دالتي الإلغاء', () {
      final RegExp timerField = RegExp(r'Timer\?\s+(_\w+)\s*;');
      final List<String> fields = timerField
          .allMatches(source)
          .map((RegExpMatch m) => m.group(1)!)
          .toList();
      expect(fields, isNotEmpty, reason: 'الفحص ده مالوش معنى لو مفيش مؤقتات');

      final String callTimers = bodyOf(source, 'void _cancelCallTimers() {');
      final String listeningTimers =
          bodyOf(source, 'void _cancelListeningTimers() {');

      for (final String field in fields) {
        final bool owned = callTimers.contains('$field?.cancel()') ||
            listeningTimers.contains('$field?.cancel()');
        expect(
          owned,
          isTrue,
          reason: 'المؤقت $field مش بيتقفل في أي دالة إلغاء — بيفضل شغال '
              'بعد ما المكالمة تخلص أو الشاشة تتفك',
        );
      }
    });

    test('كل اشتراك في الخدمة بيتلغي مع الخروج (stopListening)', () {
      final RegExp subField = RegExp(r'StreamSubscription<[^>]*>\?\s+(_\w+)\s*;');
      final List<String> fields = subField
          .allMatches(source)
          .map((RegExpMatch m) => m.group(1)!)
          .toList();
      expect(fields, isNotEmpty);

      final String stop = bodyOf(source, 'Future<void> stopListening() async {');
      for (final String field in fields) {
        expect(
          stop.contains('$field?.cancel()'),
          isTrue,
          reason: 'الاشتراك $field بيفضل مفتوح بعد الخروج من الحساب',
        );
      }
    });

    test('نهاية المكالمة بتلغي مؤقتات المكالمة مش مؤقتات الاستماع', () {
      // لو الإلغاء بقى واحد للكل، أول مكالمة بتخلص بتمنع أي مكالمة جاية
      // إنها ترن — عيب أكبر من اللي بنصلحه.
      final String callTimers = bodyOf(source, 'void _cancelCallTimers() {');
      final String listeningTimers =
          bodyOf(source, 'void _cancelListeningTimers() {');
      for (final String field in <String>['_bootWatchTimer', '_incomingTimer']) {
        expect(callTimers.contains(field), isFalse, reason: field);
        expect(listeningTimers.contains(field), isTrue, reason: field);
      }
    });
  });

  group('حارس الملكية على الملفات الحرجة التانية', () {
    /// (الملف، دوال التفكيك اللي المسار بيمر عليها).
    ///
    /// القاعدة: أي `Timer` أو `StreamSubscription` في الملف لازم يتلغي في
    /// واحدة من الدوال دي — إما مباشرة (`_x?.cancel()`) أو عن طريق متغير
    /// محلي (`final sub = _x; sub?.cancel()`) لأن النمط التاني مستخدم في
    /// الريبو. مؤقت جديد بيتنسى = التست بيفشل.
    const List<(String, List<String>)> files = <(String, List<String>)>[
      (
        'lib/features/chat/voice/voice_record_controller.dart',
        <String>['void dispose() {', 'void _cancelPlatformListeners() {'],
      ),
      (
        'lib/data/network_status.dart',
        <String>['void _apply(bool value) {', 'void debugStopLatch() {'],
      ),
    ];

    /// الملغي في واحد من الأجسام: مباشرة أو عبر alias.
    bool cancelledIn(List<String> bodies, String field) {
      final String direct =
          '${RegExp.escape(field)}\\s*\\??\\.\\s*cancel\\s*\\(';
      final String aliasAssign = '(\\w+)\\s*=\\s*${RegExp.escape(field)}\\s*;';
      for (final String body in bodies) {
        if (RegExp(direct).hasMatch(body)) return true;
        for (final RegExpMatch m in RegExp(aliasAssign).allMatches(body)) {
          final String alias = RegExp.escape(m.group(1)!);
          if (RegExp('$alias\\s*\\??\\.\\s*cancel\\s*\\(').hasMatch(body)) {
            return true;
          }
        }
      }
      return false;
    }

    for (final (String path, List<String> teardown) in files) {
      test('$path: كل مؤقت واشتراك مملوك لدالة تفكيك', () {
        final String source = File(path).readAsStringSync();
        final List<String> bodies =
            teardown.map((String sig) => bodyOf(source, sig)).toList();

        final List<String> fields = <String>[
          ...RegExp(r'Timer\?\s+(_\w+)\s*;')
              .allMatches(source)
              .map((RegExpMatch m) => m.group(1)!),
          ...RegExp(r'StreamSubscription<[^>]*>\?\s+(_\w+)\s*;')
              .allMatches(source)
              .map((RegExpMatch m) => m.group(1)!),
        ];
        expect(fields, isNotEmpty, reason: 'الفحص ده مالوش معنى من غير حقول');

        for (final String field in fields) {
          expect(
            cancelledIn(bodies, field),
            isTrue,
            reason: '$path: $field مش بيتلغي في أي دالة تفكيك — بيفضل شغال '
                'بعد ما الشاشة/الخدمة تخلص',
          );
        }
      });
    }
  });

  group('المايك بيتقفل مع الخروج من الحساب وسط مكالمة', () {
    setUp(() {
      CallService.instance.debugOnMediaReleased = null;
    });

    tearDown(() {
      CallService.instance.debugOnMediaReleased = null;
      CallService.instance.acknowledgeEnded();
    });

    test('stopListening بتمر على إغلاق الاتصال والمايك', () async {
      var released = 0;
      CallService.instance.debugOnMediaReleased = () => released++;
      // مكالمة جارية: من غير الحالة دي الدالة بتمشي على نفس المسار، بس
      // الفحص هنا بيأكد إن الحالة ما بتغيّرش السلوك.
      CallService.instance.debugSetState(
        const CallUiState(phase: CallPhase.active, note: 'مكالمة'),
      );

      await CallService.instance.stopListening();

      expect(
        released,
        1,
        reason: 'الخروج من الحساب لازم يقفل الاتصال والمايك — قبل الإصلاح '
            'المسار ده مكانش بيتنادى خالص',
      );
    });

    test('الخروج من الحساب من غير مكالمة ما بيكسرش حاجة', () async {
      var released = 0;
      CallService.instance.debugOnMediaReleased = () => released++;

      await CallService.instance.stopListening();

      // المسار بيتنادى (إرجاع جلسة الصوت مطلوب دايمًا)، والحالة بتفضل idle.
      expect(released, 1);
      expect(CallService.instance.state.phase, CallPhase.idle);
    });

    test('الخروج مرتين: مفيش انفجار ولا تكرار للمكالمة', () async {
      var released = 0;
      CallService.instance.debugOnMediaReleased = () => released++;
      CallService.instance.debugSetState(
        const CallUiState(phase: CallPhase.active, note: 'مكالمة'),
      );

      await CallService.instance.stopListening();
      await CallService.instance.stopListening();

      expect(released, 2);
      // أول خروج قفل المكالمة، فالتاني مالقاش مكالمة يقفلها.
      expect(CallService.instance.state.phase, CallPhase.ended);
    });
  });
}
