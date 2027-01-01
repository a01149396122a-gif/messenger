import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/voice/audio_recorder_adapter.dart';
import 'package:messenger/features/chat/voice/voice_record_controller.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

/// **مكان الكتابة للكتابة، مش للتسجيل.**
///
/// الإيماءة كانت ماسكة شريط الكتابة كله: أي نزول في الكومبوزر — بما فيهم
/// خانة الكتابة — كان بيبدأ `onPointerDown` على ماكينة التسجيل، وبعد ١٣٠ms
/// التسجيل بيبدأ والشريط بيتحوّل لشريط تسجيل. يعني اللي كان بيدوس عشان
/// يكتب كان بيلاقي نفسه بيسجّل صوت.
///
/// flutter test test/composer_typing_not_recording_test.dart

class _FakeAdapter implements AudioRecorderAdapter {
  @override
  Stream<AudioCaptureState> get stateChanges =>
      const Stream<AudioCaptureState>.empty();
  @override
  Stream<AudioCaptureStop> get stoppedEvents =>
      const Stream<AudioCaptureStop>.empty();

  int starts = 0;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  }) async {
    starts++;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<String?> stop() async => '/tmp/fake.m4a';
  @override
  Future<void> cancel() async {}
  @override
  Future<void> dispose() async {}
  @override
  Future<double> readDbFs() async => -20;
}

class _FakeStore implements VoiceTempFileStore {
  @override
  Future<int> sizeOf(String path) async => 24000;
  @override
  Future<void> delete(String path) async {}
}

VoiceRecordController _voice(_FakeAdapter adapter) => VoiceRecordController(
      recorder: adapter,
      fileStore: _FakeStore(),
      buildFilePath: (String id) async => '/tmp/$id.m4a',
      generateLocalId: () => 'local-1',
      isHighQuality: () => false,
      onReadyToSend: (RecordedVoicePayload p) {},
      onQuickTapHint: () {},
      onPermissionDenied: () {},
      onRecorderError: (Object e) {},
    );

Widget _bar({
  required VoiceRecordController voice,
  required TextEditingController text,
  required FocusNode focus,
}) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: AppTheme.dark(),
    home: Scaffold(
      backgroundColor: AppChatColors.dark.chatBackground,
      body: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: 390,
          child: ChatComposerBar(
            canWrite: true,
            recording: false,
            startingRecording: false,
            controller: text,
            focusNode: focus,
            focused: false,
            sideInset: 8,
            enterSends: false,
            sendingMedia: false,
            sendingText: false,
            sendingVoice: false,
            voiceUnsupported: false,
            recordingLabel: 'جاري التسجيل',
            recordingLimitLabel: '١:٠٠',
            onKeyEvent: (FocusNode n, KeyEvent e) => KeyEventResult.ignored,
            onChanged: (String v) {},
            onSend: () {},
            onStartRecording: () {},
            onCancelRecording: () {},
            onFinishRecording: () {},
            onOpenStickers: () {},
            onOpenAttachments: () {},
            onOpenCamera: () {},
            voice: voice,
          ),
        ),
      ),
    ),
  );
}

void main() {
  late _FakeAdapter adapter;
  late VoiceRecordController voice;
  late TextEditingController text;
  late FocusNode focus;

  setUp(() {
    adapter = _FakeAdapter();
    voice = _voice(adapter);
    text = TextEditingController();
    focus = FocusNode();
  });

  tearDown(() {
    voice.dispose();
    text.dispose();
    focus.dispose();
  });

  Future<void> pumpBar(WidgetTester tester) async {
    await tester.pumpWidget(_bar(voice: voice, text: text, focus: focus));
    await tester.pump(const Duration(milliseconds: 16));
  }

  testWidgets('الدوس في خانة الكتابة بيديها الفوكس ومش بيبدأ تسجيل',
      (WidgetTester tester) async {
    await pumpBar(tester);
    await tester.tap(find.byType(TextField));
    // أكتر من نافذة التسليح (١٣٠ms): لو التسجيل بدأ، كان هيبان هنا.
    await tester.pump(const Duration(milliseconds: 250));

    expect(focus.hasFocus, isTrue, reason: 'الدوس في الحقل لازم يفوّكسه');
    expect(voice.state, VoiceRecordState.idle,
        reason: 'الدوس في الحقل مش إيماءة تسجيل');
    expect(adapter.starts, 0, reason: 'مفيش تسجيل بدأ من الحقل');
  });

  testWidgets('الضغط الطويل في خانة الكتابة مش بيبدأ تسجيل',
      (WidgetTester tester) async {
    await pumpBar(tester);
    // الضغط الطويل هو اللي بيحدد النص: لازم يفضل للحقل.
    await tester.longPress(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 250));

    expect(voice.state, VoiceRecordState.idle,
        reason: 'الضغط الطويل في الحقل مش تسجيل');
    expect(adapter.starts, 0);
  });

  testWidgets('السحب جوه خانة الكتابة مش بيبدأ تسجيل',
      (WidgetTester tester) async {
    await pumpBar(tester);
    final Offset center = tester.getCenter(find.byType(TextField));
    final TestGesture gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 20));
    await gesture.moveBy(const Offset(-60, 0));
    await tester.pump(const Duration(milliseconds: 250));
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));

    expect(voice.state, VoiceRecordState.idle,
        reason: 'سحب جوه الحقل (تحديد نص) مش تسجيل');
    expect(adapter.starts, 0);
  });

  testWidgets('الضغط المطوّل على سهم الإرسال ما يبدأش تسجيل',
      (WidgetTester tester) async {
    text.text = 'رسالة';
    await pumpBar(tester);
    final Finder send = find.byIcon(Icons.send_rounded);
    expect(send, findsOneWidget);

    final TestGesture gesture = await tester.startGesture(tester.getCenter(send));
    await tester.pump(const Duration(milliseconds: 250));
    expect(voice.state, VoiceRecordState.idle);
    expect(adapter.starts, 0);

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));
    expect(voice.state, VoiceRecordState.idle);
    expect(adapter.starts, 0);
  });

  testWidgets('الضغط الطويل على المايك بيبدأ تسجيل',
      (WidgetTester tester) async {
    await pumpBar(tester);
    final Finder mic = find.byIcon(Icons.mic_rounded);
    expect(mic, findsOneWidget);

    final TestGesture gesture = await tester.startGesture(tester.getCenter(mic));
    await tester.pump(const Duration(milliseconds: 250));

    expect(voice.state, isNot(VoiceRecordState.idle),
        reason: 'المايك هو اللي بيبدأ التسجيل');

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 250));
  });
}
