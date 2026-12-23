import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/voice/audio_recorder_adapter.dart';
import 'package:messenger/features/chat/voice/voice_record_controller.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/core/design_tokens/voice_tokens.dart';

/// لقطات شريط الكتابة بصوت: القديم جنب الجديد في حالاته.
/// flutter test test/voice_composer_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

Future<void> _loadFonts() async {
  final noto = File('/tmp/fonts/NotoSansArabic.ttf');
  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final f = File('$_sdkFonts/Roboto-$name.ttf');
    if (f.existsSync()) {
      roboto.addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    }
  }
  if (noto.existsSync()) {
    roboto.addFont(Future<ByteData>.value(ByteData.view(noto.readAsBytesSync().buffer)));
  }
  await roboto.load();

  final cairo = FontLoader(AppFonts.family);
  for (final name in <String>['Regular', 'SemiBold', 'Bold']) {
    final f = File('assets/fonts/cairo/Cairo-$name.ttf');
    if (f.existsSync()) {
      cairo.addFont(Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)));
    }
  }
  await cairo.load();

  final fallback = FontLoader('FlutterTest');
  if (noto.existsSync()) {
    fallback.addFont(Future<ByteData>.value(ByteData.view(noto.readAsBytesSync().buffer)));
  }
  await fallback.load();
}

class _FakeAdapter implements AudioRecorderAdapter {
  int _i = 0;
  static const List<double> _levels = <double>[-46, -28, -14, -9, -22, -35, -11, -7, -19, -30];
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<void> start({required String filePath, required int sampleRateHz, required int bitRateBps}) async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<String?> stop() async => '/tmp/fake.m4a';
  @override
  Future<void> cancel() async {}
  @override
  Future<double> readDbFs() async => _levels[_i++ % _levels.length];
}

class _FakeStore implements VoiceTempFileStore {
  @override
  Future<int> sizeOf(String path) async => 24000;
  @override
  Future<void> delete(String path) async {}
}

VoiceRecordController _controller() => VoiceRecordController(
      recorder: _FakeAdapter(),
      fileStore: _FakeStore(),
      buildFilePath: (String id) async => '/tmp/$id.m4a',
      generateLocalId: () => 'local-1',
      isHighQuality: () => false,
      onReadyToSend: (RecordedVoicePayload p) {},
      onQuickTapHint: () {},
      onPermissionDenied: () {},
      onRecorderError: (Object e) {},
    );

Widget _bar({VoiceRecordController? voice, String text = ''}) {
  final base = AppTheme.dark();
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.family),
    extensions: <ThemeExtension<dynamic>>[AppChatColors.dark],
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: theme,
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
            controller: TextEditingController(text: text),
            focusNode: FocusNode(),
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
            voice: voice,
          ),
        ),
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  Future<void> shoot(WidgetTester tester, String name, Widget w) async {
    tester.view.physicalSize = const Size(390, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(w);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
  }

  testWidgets('شريط قديم', skip: !_fontsReady, (WidgetTester tester) async {
    await shoot(tester, 'composer_legacy', _bar(text: ''));
  });

  testWidgets('شريط جديد فاضي', skip: !_fontsReady, (WidgetTester tester) async {
    await shoot(tester, 'composer_idle', _bar(voice: _controller()));
  });

  testWidgets('شريط جديد بيسجل', skip: !_fontsReady, (WidgetTester tester) async {
    final VoiceRecordController c = _controller();
    c.onPointerDown(const Offset(200, 700));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot(tester, 'composer_holding', _bar(voice: c));
    c.dispose();
    await tester.pump();
  });

  testWidgets('شريط جديد مقفول', skip: !_fontsReady, (WidgetTester tester) async {
    final VoiceRecordController c = _controller();
    c.onPointerDown(const Offset(200, 700));
    await tester.pump(const Duration(milliseconds: 200));
    c.onPointerMove(const Offset(200, 700 - VoiceTokens.lockThresholdPx - 10),
        direction: TextDirection.rtl);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await shoot(tester, 'composer_locked', _bar(voice: c));
    c.dispose();
    await tester.pump();
  });
}
