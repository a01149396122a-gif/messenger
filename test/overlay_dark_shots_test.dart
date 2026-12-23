import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

/// لقطة لقائمة الضغط المطوّل بالثيم الأسود اللي المستخدم بيشتغل بيه.
Future<void> _loadEmoji() async {
  final File f = File('/tmp/fonts/NotoEmoji.ttf');
  if (!f.existsSync()) return;
  final FontLoader l = FontLoader('NotoColorEmoji');
  l.addFont(
    Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
  );
  await l.load();
}

void main() {
  setUpAll(_loadEmoji);
  testWidgets('overlay dark rtl', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final ThemeData base = AppTheme.dark();
    const Rect bubbleRect = Rect.fromLTRB(150, 420, 372, 480);

    await tester.pumpWidget(
      MaterialApp(
        theme: base.copyWith(
          extensions: <ThemeExtension<dynamic>>[AppChatColors.dark],
          // الرندر في الاختبار مش بيورّث خط إيموجي من النظام، فالرموز
          // كانت بتطلع مربعات فاضية. بنحمّل NotoEmoji كخط احتياطي.
          textTheme: base.textTheme.apply(
            fontFamilyFallback: const <String>['NotoColorEmoji'],
          ),
        ),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (BuildContext context) => Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Stack(
              children: <Widget>[
                const Positioned(
                  top: 120,
                  right: 16,
                  child: _FakeBubble(text: 'السلام عليكم، إيه الأخبار؟'),
                ),
                const Positioned(
                  top: 190,
                  left: 16,
                  child: _FakeBubble(
                    text: 'تمام الحمد لله، انت عامل إيه؟',
                    mine: true,
                  ),
                ),
                const Positioned(
                  top: 640,
                  right: 16,
                  child: _FakeBubble(text: 'هكلمك بعد شوية'),
                ),
                Positioned.fill(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: TextButton(
                      onPressed: () => showMessageContextOverlay(
                        context: context,
                        bubbleGlobalRect: bubbleRect,
                        bubblePreview: const _FakeBubble(
                          text: 'أكيد، نتقابل بكره الساعة ٧',
                        ),
                        reactionPalette: const <String>[
                          '❤️', '👍', '😂', '😮', '😢', '🙏',
                        ],
                        selectedReactions: const <String>{},
                        actions: MessageContextAction.buildStandardActions(
                          isMine: false,
                          hasText: true,
                          isPinned: false,
                          isStarred: false,
                          createdAt: DateTime.now(),
                          editWindowSeconds: 900,
                          deleteEveryoneSeconds: 3600,
                          now: DateTime.now(),
                          canDeleteOther: false,
                        ),
                        accentColor: const Color(0xFF18D2A6),
                        onReactionSelected: (_) {},
                        onActionSelected: (_) {},
                      ),
                      child: const Text('open'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/overlay/overlay_dark_rtl.png'),
    );
  });
}

class _FakeBubble extends StatelessWidget {
  const _FakeBubble({required this.text, this.mine = false});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    return Container(
      constraints: const BoxConstraints(maxWidth: 222),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: mine ? c.outgoingBubble : c.incomingBubble,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: mine ? c.outgoingText : c.incomingText,
          fontSize: 15,
        ),
      ),
    );
  }
}
