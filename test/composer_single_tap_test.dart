import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/theme/app_theme.dart';

/// زر التسجيل وزر إنهاء المكالمة بيمروا كلهم على Pressable. الضغطة الحقيقية
/// (نزول، كام فريم، رفع) هي اللي بتكشف إن الضغطة بتتاكل، مش `tester.tap`
/// اللي بتبعت النزول والرفع في نفس الفريم.
Future<void> _realTap(WidgetTester t, Finder f) async {
  final TestGesture g = await t.startGesture(t.getCenter(f));
  await t.pump(const Duration(milliseconds: 40));
  await t.pump(const Duration(milliseconds: 40));
  await g.up();
  await t.pumpAndSettle();
}

Widget _composer({
  required TextEditingController controller,
  required VoidCallback onStartRecording,
  required VoidCallback onSend,
}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: ChatComposerBar(
          canWrite: true,
          recording: false,
          startingRecording: false,
          controller: controller,
          focusNode: FocusNode(),
          focused: false,
          sideInset: 0,
          enterSends: true,
          sendingMedia: false,
          sendingText: false,
          sendingVoice: false,
          voiceUnsupported: false,
          recordingLabel: 'جاري التسجيل',
          recordingLimitLabel: '٠:٦٠',
          onKeyEvent: (FocusNode node, KeyEvent event) => KeyEventResult.ignored,
          onChanged: (_) {},
          onSend: onSend,
          onStartRecording: onStartRecording,
          onCancelRecording: () {},
          onFinishRecording: () {},
          onOpenStickers: () {},
          onOpenAttachments: () {},
          onOpenCamera: () {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('زر التسجيل: ضغطة حقيقية واحدة = بدء تسجيل واحد',
      (WidgetTester t) async {
    int starts = 0;
    final TextEditingController controller = TextEditingController();
    await t.pumpWidget(_composer(
      controller: controller,
      onStartRecording: () => starts++,
      onSend: () {},
    ));
    await _realTap(t, find.byIcon(Icons.mic_rounded));
    expect(starts, 1,
        reason: 'الضغطة بتتاكل لو الشجرة اتغيّرت تحت الصباع');
  });

  testWidgets('زر الإرسال: ضغطة حقيقية واحدة = إرسال واحد',
      (WidgetTester t) async {
    int sends = 0;
    final TextEditingController controller = TextEditingController(text: 'أهلاً');
    await t.pumpWidget(_composer(
      controller: controller,
      onStartRecording: () {},
      onSend: () => sends++,
    ));
    await _realTap(t, find.byIcon(Icons.send_rounded));
    expect(sends, 1);
  });
}
