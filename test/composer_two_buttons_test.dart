import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/widgets/circle_action_button.dart';
import 'package:messenger/theme/app_theme.dart';

/// **الإرسال ظاهر على طول، والمايك زرار تاني منفصل جنبه.**
///
/// قبل كده كان زر واحد بيتبدّل: مايك والحقل فاضي، وسهم إرسال أول ما يكتب
/// حرف. يعني الإرسال كان مستخبي ورا الكتابة.
///
/// flutter test test/composer_two_buttons_test.dart

const ValueKey<String> _sendKey = ValueKey<String>('composer-send');

Widget _composer({
  required TextEditingController controller,
  VoidCallback? onStartRecording,
  VoidCallback? onSend,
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
          onSend: onSend ?? () {},
          onStartRecording: onStartRecording ?? () {},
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
  testWidgets('١: الزرارين موجودين والحقل فاضي', (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    expect(find.byIcon(Icons.send_rounded), findsOneWidget,
        reason: 'سهم الإرسال ظاهر وإنت في الشات، مش مستخبي');
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget,
        reason: 'المايك زرار منفصل جنبه وظاهر برضه');
  });

  testWidgets('٢: الزرارين لسه موجودين بعد الكتابة', (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    // بنكتب على الكونترولر مباشرة: enterText بيسيب batch edit مفتوح في
    // الـIME وبيطلّع «unfinished batch edits» في التست.
    controller.text = 'أهلاً';
    await t.pump();

    expect(find.byIcon(Icons.send_rounded), findsOneWidget,
        reason: 'الإرسال بيفضل ظاهر بعد أول حرف');
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget,
        reason: 'المايك ما بيختفيش لما تكتب — ده كان العيب الأصلي');
  });

  testWidgets('٣: الإرسال بيبعت', (WidgetTester t) async {
    int sends = 0;
    final TextEditingController controller =
        TextEditingController(text: 'أهلاً');
    addTearDown(controller.dispose);
    await t.pumpWidget(
      _composer(controller: controller, onSend: () => sends++),
    );

    await t.tap(find.byIcon(Icons.send_rounded));
    await t.pump();

    expect(sends, 1);
  });

  testWidgets('٤: المايك بيبدأ تسجيل', (WidgetTester t) async {
    int starts = 0;
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(
      _composer(controller: controller, onStartRecording: () => starts++),
    );

    await t.tap(find.byIcon(Icons.mic_rounded));
    await t.pump();

    expect(starts, 1);
  });

  testWidgets('٥: الإرسال معطّل والحقل فاضي، وشغّال بعد حرف',
      (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    ChatCircleAction send() =>
        t.widget<ChatCircleAction>(find.byKey(_sendKey));

    expect(send().onPressed, isNull,
        reason: 'فاضي: الزر ظاهر بس معطّل');

    controller.text = 'أ';
    await t.pump();

    expect(send().onPressed, isNotNull,
        reason: 'أول حرف بيلوّن الزر ويشغّله');
  });
}
