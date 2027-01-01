import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_composer_bar.dart';
import 'package:messenger/features/chat/widgets/circle_action_button.dart';
import 'package:messenger/theme/app_theme.dart';

/// **زر واحد ثابت: مايك لما الحقل فاضي، وسهم إرسال بعد الكتابة.**
///
/// flutter test test/composer_two_buttons_test.dart

const ValueKey<String> _actionKey = ValueKey<String>('composer-action');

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
  testWidgets('١: زر واحد، مايك والحقل فاضي', (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsNothing);
    expect(find.byKey(_actionKey), findsOneWidget);
  });

  testWidgets('٢: نفس الزر يتحول لسهم إرسال بعد الكتابة',
      (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    controller.text = 'أهلاً';
    await t.pump();

    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
    expect(find.byIcon(Icons.mic_rounded), findsNothing);
    expect(find.byKey(_actionKey), findsOneWidget);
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

  testWidgets('٥: مساحة اللمس ومفتاح الزر ثابتين بين المايك والإرسال',
      (WidgetTester t) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    await t.pumpWidget(_composer(controller: controller));

    ChatCircleAction action() =>
        t.widget<ChatCircleAction>(find.byKey(_actionKey));
    expect(action().onPressed, isNotNull);
    final Size micSize = t.getSize(find.byKey(_actionKey));
    expect(micSize.width, Sizes.touchTargetMin);
    expect(micSize.height, Sizes.touchTargetMin);

    controller.text = 'أ';
    await t.pump();

    expect(action().onPressed, isNotNull);
    expect(t.getSize(find.byKey(_actionKey)), micSize);
    expect(find.byIcon(Icons.send_rounded), findsOneWidget);
  });
}
