// تدقيق سلوك: شريط التسجيل الصوتي.
//
// الاختبارات دي بتقيس السلوك نفسه (عدّاد، إلغاء، قفل، إرسال، إذن، تخلّص،
// سقف المدة) مش وجود الويدجت. الماكينة بتتحقن بعدّاد مزيف وميكروفون مزيف
// ومخزن ملفات مزيف، فكل رقم هنا معروف بالظبط.
//
// بيتشغل بـ: flutter test test/audit/voice_recording_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';
import 'package:messenger/features/chat/voice/audio_recorder_adapter.dart';
import 'package:messenger/features/chat/voice/voice_composer_widgets.dart';
import 'package:messenger/features/chat/voice/voice_record_controller.dart';

/// عدّاد مدة بيتحكم فيه الاختبار.
class _FakeWatch implements Stopwatch {
  int _ms = 0;
  bool _running = false;

  // زي الساعة الحقيقية: الوقت مابيمشيش وهي واقفة.
  void advance(int ms) {
    if (_running) _ms += ms;
  }

  @override
  Duration get elapsed => Duration(milliseconds: _ms);
  @override
  int get elapsedMicroseconds => _ms * 1000;
  @override
  int get elapsedMilliseconds => _ms;
  @override
  int get elapsedTicks => _ms * 1000;
  @override
  int get frequency => 1000000;
  @override
  bool get isRunning => _running;
  @override
  void reset() => _ms = 0;
  @override
  void start() => _running = true;
  @override
  void stop() => _running = false;
}

class _FakeRecorder implements AudioRecorderAdapter {
  @override
  Stream<AudioCaptureState> get stateChanges =>
      const Stream<AudioCaptureState>.empty();
  @override
  Stream<AudioCaptureStop> get stoppedEvents =>
      const Stream<AudioCaptureStop>.empty();

  _FakeRecorder({this.permission = true});

  bool permission;
  int hasPermissionCount = 0;
  int requestCount = 0;
  int startCount = 0;
  int stopCount = 0;
  int cancelCount = 0;
  String? startedPath;

  @override
  Future<bool> hasPermission() async {
    hasPermissionCount++;
    return permission;
  }

  @override
  Future<bool> requestPermission() async {
    requestCount++;
    return permission;
  }

  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    startCount++;
    startedPath = filePath;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<String?> stop() async {
    stopCount++;
    return startedPath;
  }

  @override
  Future<void> cancel() async => cancelCount++;

  @override
  Future<void> dispose() async {}

  @override
  Future<double> readDbFs() async => -20;
}

class _FakeStore implements VoiceTempFileStore {
  final List<String> deleted = <String>[];

  @override
  Future<int> sizeOf(String path) async => 4096;

  @override
  Future<void> delete(String path) async => deleted.add(path);
}

class _Harness {
  _Harness({bool permission = true}) {
    recorder = _FakeRecorder(permission: permission);
    controller = VoiceRecordController(
      recorder: recorder,
      fileStore: store,
      buildFilePath: (String id) async => '/tmp/voice_$id.m4a',
      generateLocalId: () => 'voice-1',
      isHighQuality: () => false,
      onReadyToSend: sent.add,
      onQuickTapHint: () => hints++,
      onPermissionDenied: () => denials++,
      onRecorderError: errors.add,
      elapsedWatch: watch,
    );
  }

  late final _FakeRecorder recorder;
  late final VoiceRecordController controller;
  final _FakeStore store = _FakeStore();
  final _FakeWatch watch = _FakeWatch();
  final List<RecordedVoicePayload> sent = <RecordedVoicePayload>[];
  final List<Object> errors = <Object>[];
  int hints = 0;
  int denials = 0;

  bool _disposed = false;

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    controller.dispose();
  }
}

const Offset _mic = Offset(20, 600);

/// بتمسك الزرار: نزول، نافذة التسليح، وبعدها التسجيل شغال.
Future<void> _hold(WidgetTester tester, _Harness h) async {
  h.controller.onPointerDown(_mic);
  await tester.pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
  await tester.pump();
  await tester.pump();
}

/// بتمرّر ثانية كاملة على العدّاد والعدّاد الدوري بتاع العيّنات.
Future<void> _second(WidgetTester tester, _Harness h, {int count = 1}) async {
  for (var i = 0; i < count; i++) {
    h.watch.advance(1000);
    await tester.pump(const Duration(milliseconds: VoiceTokens.sampleIntervalMs));
  }
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3V|$behavior|$token|$detail');
}

/// مفتاح زرار المايك الوهمي جوه الشريط — الإيماءة لازم تبدأ منه.
const Key _micButtonKey = ValueKey<String>('probe-mic');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('العدّاد: بيبدأ من صفر وبيزيد ثانية كل ثانية، وبيقف لما التسجيل يقف',
      (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    expect(h.controller.state, VoiceRecordState.holding,
        reason: 'التسجيل مابدأش بعد نافذة التسليح');
    expect(h.controller.elapsed.value, Duration.zero,
        reason: 'العدّاد مابدأش من صفر');

    await _second(tester, h);
    expect(h.controller.elapsed.value, const Duration(seconds: 1),
        reason: 'العدّاد مازادش ثانية بعد ثانية');
    await _second(tester, h, count: 2);
    expect(h.controller.elapsed.value, const Duration(seconds: 3),
        reason: 'العدّاد مازادش مع الثواني اللي بعدها');

    // إيقاف: الإرسال بيوقف العدّاد والعدّاد الدوري.
    await h.controller.sendRecording();
    await tester.pump();
    final Duration atStop = h.controller.elapsed.value;
    await _second(tester, h, count: 3);
    expect(h.controller.elapsed.value, atStop,
        reason: 'العدّاد كمل بعد ما التسجيل وقف');
    _verdict('العدّاد', 'شغال', '٠ → ١ → ٣ ثواني، وبيقف عند الإرسال');
  });

  testWidgets('العدّاد: مش بيتزوّد مرتين لو حصل rebuild', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h);
    expect(h.controller.elapsed.value, const Duration(seconds: 1));

    // rebuild بيسأل عن القيمة من غير ما يعدّي ثانية: الرقم لازم يفضل زي ما هو.
    h.controller.notifyListeners();
    h.controller.notifyListeners();
    await tester.pump();
    expect(h.controller.elapsed.value, const Duration(seconds: 1),
        reason: 'العدّاد اتزوّد من غير ثانية حقيقية');
    _verdict('العدّاد مع rebuild', 'شغال', 'القيمة من الساعة مش عدّاد بيزيد');
  });

  testWidgets('الإلغاء بالسحب برّه: رجوع للحالة الأولى ومفيش رفع', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h, count: 2);
    expect(h.controller.elapsed.value, const Duration(seconds: 2));

    // RTL: الإلغاء سحب لليمين بمسافة العتبة.
    h.controller.onPointerMove(
      _mic + const Offset(VoiceTokens.cancelThresholdPx + 4, 0),
      direction: TextDirection.rtl,
    );
    await tester.pump();
    await tester.pump();

    expect(h.controller.state, VoiceRecordState.idle,
        reason: 'الإلغاء مارجّعش الحالة لـidle');
    expect(h.controller.elapsed.value, Duration.zero,
        reason: 'العدّاد ماتصفّرش بعد الإلغاء');
    expect(h.recorder.cancelCount, 1, reason: 'الميكروفون ماتقفلش');
    expect(h.sent, isEmpty, reason: 'الإلغاء بعت حمولة للرفع');
    expect(h.store.deleted, isNotEmpty,
        reason: 'الملف المؤقت ماتمسحش بعد الإلغاء');
    _verdict('الإلغاء بالسحب', 'شغال', 'idle + عدّاد صفر + مفيش رفع');
  });

  testWidgets('القفل: سيب الإصبع مش بيوقف التسجيل', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h);

    h.controller.onPointerMove(
      _mic + const Offset(0, -(VoiceTokens.lockThresholdPx + 4)),
      direction: TextDirection.rtl,
    );
    await tester.pump();
    expect(h.controller.state, VoiceRecordState.locked,
        reason: 'السحب لأعلى ماقفلش التسجيل');

    h.controller.onPointerUp();
    await tester.pump();
    await tester.pump();
    expect(h.controller.state, VoiceRecordState.locked,
        reason: 'رفع الإصبع بعد القفل وقّف التسجيل');
    expect(h.sent, isEmpty, reason: 'القفل بعت من غير ما المستخدم يدوس إرسال');

    await _second(tester, h, count: 2);
    expect(h.controller.elapsed.value, const Duration(seconds: 3),
        reason: 'العدّاد وقف بعد القفل');
    _verdict('القفل', 'شغال', 'الإصبع بيتشال والتسجيل مكمل والعدّاد شغال');
  });

  testWidgets('الإرسال: ملف واحد بس حتى لو دُس مرتين بسرعة', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h, count: 2);

    // دوسة إرسال مزدوجة: التانية بتيجي والتسجيل لسه في `finalizing`.
    final Future<void> first = h.controller.sendRecording();
    final Future<void> second = h.controller.sendRecording();
    await Future.wait<void>(<Future<void>>[first, second]);
    await tester.pump();

    expect(h.sent, hasLength(1),
        reason: 'دستين بسرعة بعتوا ${h.sent.length} حمولة');
    expect(h.recorder.stopCount, 1,
        reason: 'الميكروفون اتقفل ${h.recorder.stopCount} مرة');
    _verdict('الإرسال مرة واحدة', 'شغال', 'دستين = حمولة واحدة وstop واحد');
  });

  testWidgets('الإذن مرفوض: مفيش تسجيل ومفيش ملف وإشعار للمستخدم',
      (tester) async {
    final h = _Harness(permission: false);
    addTearDown(h.dispose);
    await _hold(tester, h);

    expect(h.controller.state, VoiceRecordState.idle,
        reason: 'الشريط مارجعش لحالته بعد رفض الإذن');
    expect(h.recorder.startCount, 0, reason: 'التسجيل اتعمل من غير إذن');
    expect(h.recorder.hasPermissionCount + h.recorder.requestCount, 2,
        reason: 'الإذن مااتسألش بالطريقتين');
    expect(h.denials, 1, reason: 'مفيش إشعار للمستخدم برفض الإذن');
    expect(h.store.deleted, isEmpty,
        reason: 'اتمسح ملف مش موجود أصلًا');
    _verdict('الإذن مرفوض', 'شغال', 'idle + صفر تسجيل + onPermissionDenied');
  });

  testWidgets('التخلص من الشاشة أثناء التسجيل: مفيش تايمر ولا setState بعد dispose',
      (tester) async {
    final h = _Harness();
    await _hold(tester, h);
    await _second(tester, h);
    expect(h.controller.state, VoiceRecordState.holding);

    h.dispose();
    // لو فيه تايمر فضل شغال، الـpump ده هيقصف setState على controller
    // متخلّص منه ويرمي استثناء.
    await tester.pump(const Duration(seconds: 5));
    expect(tester.takeException(), isNull,
        reason: 'في استثناء بعد التخلص من الشاشة');
    expect(h.recorder.cancelCount, greaterThanOrEqualTo(1),
        reason: 'الميكروفون ماقفلش بعد التخلص من الشاشة');
    _verdict('التخلص أثناء التسجيل', 'شغال', 'التايمرات اتلغت والميكروفون اتقفل');
  });

  testWidgets('سقف المدة: بيوقف لوحده عند ١٥ دقيقة وبيسيب القرار للمستخدم',
      (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h, count: VoiceTokens.maxRecordingMs ~/ 1000);

    expect(h.controller.state, VoiceRecordState.limitReached,
        reason: 'التسجيل ماوقفش لوحده عند السقف');
    expect(h.controller.elapsed.value,
        const Duration(milliseconds: VoiceTokens.maxRecordingMs),
        reason: 'العدّاد ماثبتش على السقف');
    expect(h.sent, isEmpty, reason: 'التسجيل اتبعت لوحده من غير قرار المستخدم');
    expect(h.store.deleted, isEmpty, reason: 'الصوت اتمسح لوحده');

    await _second(tester, h, count: 5);
    expect(h.controller.elapsed.value,
        const Duration(milliseconds: VoiceTokens.maxRecordingMs),
        reason: 'العدّاد كمل بعد السقف');

    await h.controller.sendRecording();
    await tester.pump();
    expect(h.sent, hasLength(1), reason: 'الإرسال بعد السقف ماشتغلش');
    expect(h.sent.single.durationMs, VoiceTokens.maxRecordingMs,
        reason: 'المدة المبعوتة مش مدة السقف');
    _verdict('سقف المدة', 'شغال',
        'بيقف عند ١٥ دقيقة، مفيش إرسال ولا مسح لوحده، والمستخدم بيبعت');
  });

  testWidgets('سقف المدة: المستخدم يقدر يلغي بدل ما يبعت', (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    await _hold(tester, h);
    await _second(tester, h, count: VoiceTokens.maxRecordingMs ~/ 1000);
    expect(h.controller.state, VoiceRecordState.limitReached);

    await h.controller.cancelRecording();
    await tester.pump();
    expect(h.controller.state, VoiceRecordState.idle,
        reason: 'الإلغاء بعد السقف مارجّعش الحالة لـidle');
    expect(h.sent, isEmpty, reason: 'الإلغاء بعد السقف بعت حاجة');
    expect(h.store.deleted, isNotEmpty, reason: 'الملف ماتمسحش بعد الإلغاء');
    _verdict('سقف المدة (إلغاء)', 'شغال', 'الإلغاء بعد السقف بيمسح ويرجّع idle');
  });

  testWidgets('تعارض الإيماءات: السحب على الشريط مش سكرول للّيست',
      (tester) async {
    final h = _Harness();
    addTearDown(h.dispose);
    final ScrollController scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(
            controller: scroll,
            children: <Widget>[
              // المايك بس هو اللي بيبدأ التسجيل (`VoiceRecordHost.onPointerDown`
              // بيتأكد إن النزول جوه `VoiceMicAnchor`). النسخة الأولى من التست
              // كانت بتدوس في وسط الشريط من غير مايك أصلًا، فماكانش فيه أي
              // مسار يبدأ التسجيل — فشل تجهيز مش عيب في الإيماءات.
              VoiceRecordHost(
                controller: h.controller,
                child: const SizedBox(
                  height: 80,
                  width: double.infinity,
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: VoiceMicAnchor(
                      child: SizedBox(
                        key: _micButtonKey,
                        width: 56,
                        height: 56,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();

    final Offset bar = tester.getCenter(find.byKey(_micButtonKey));
    final TestGesture gesture = await tester.startGesture(bar);
    await tester.pump(const Duration(milliseconds: VoiceTokens.armingDelayMs));
    await tester.pump();
    await tester.pump();
    expect(h.controller.state, VoiceRecordState.holding,
        reason: 'المسكة على الشريط مابدأتش التسجيل');

    await gesture.moveBy(const Offset(0, -(VoiceTokens.lockThresholdPx + 10)));
    await tester.pump();
    expect(h.controller.state, VoiceRecordState.locked,
        reason: 'السحب لأعلى على الشريط ماقفلش التسجيل');

    expect(scroll.offset, 0.0,
        reason: 'السحب على الشريط اتحسب سكرول في الليست (offset=${scroll.offset})');
    await gesture.up();
    await tester.pump();
    _verdict('تعارض الإيماءات', 'شغال',
        'السحب على الشريط بيقفل التسجيل ومابيسكرولش الليست');
  });
}
