import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// لقطة شاشة لقائمة الرسالة المطوّلة على مقاس ٤١٢، عربي (RTL)، وثيم غامق.
///
/// بيتشغل بـ:
///   flutter test test/message_overlay_shot_test.dart --update-goldens
String get _sdkFonts {
  final String? fromEnv = Platform.environment['FLUTTER_ROOT'];
  final String root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

File get _fallbackArabic => File('/tmp/fonts/NotoSansArabic.ttf');

Future<void> _loadFonts() async {
  final File iconFile = File('${_sdkFonts}/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final FontLoader roboto = FontLoader('Roboto');
  for (final String name in <String>['Regular', 'Medium', 'Bold']) {
    final File file = File('${_sdkFonts}/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (_fallbackArabic.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(_fallbackArabic.readAsBytesSync().buffer),
      ),
    );
  }
  final File emoji = File('/tmp/fonts/Emoji.ttf');
  if (emoji.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(emoji.readAsBytesSync().buffer)),
    );
  }
  await roboto.load();

  final FontLoader emojiFamily = FontLoader('Emoji');
  final File emojiFile = File('/tmp/fonts/Emoji.ttf');
  if (emojiFile.existsSync()) {
    emojiFamily.addFont(
      Future<ByteData>.value(
        ByteData.view(emojiFile.readAsBytesSync().buffer),
      ),
    );
    await emojiFamily.load();
  }

  final FontLoader cairo = FontLoader('Cairo');
  var has = false;
  for (final String weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final File file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    has = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (has) {
    final File emoji = File('/tmp/fonts/Emoji.ttf');
    if (emoji.existsSync()) {
      cairo.addFont(
        Future<ByteData>.value(ByteData.view(emoji.readAsBytesSync().buffer)),
      );
    }
    await cairo.load();
  }
}

/// الفقاعة اللي بتترفع فوق الشات — نفس مقاس وشكل فقاعة الرسالة.
class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('preview-bubble'),
      padding: const EdgeInsetsDirectional.only(
        start: Space.u12,
        end: Space.u12,
        top: Space.u8,
        bottom: Space.u8,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF075E54),
        borderRadius: BorderRadius.circular(Radii.r12),
      ),
      child: const Text(
        'يب اليوم خلصت الامتحانات',
        textDirection: TextDirection.rtl,
        style: TextStyle(fontFamily: 'Cairo', color: Colors.white, fontSize: 16),
      ),
    );
  }
}

void main() {
  testWidgets('overlay 412 RTL dark', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final GlobalKey hostKey = GlobalKey();
    late BuildContext hostContext;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark().copyWith(
          textTheme: AppTheme.dark().textTheme.apply(
            fontFamilyFallback: const <String>['Emoji'],
          ),
        ),
        debugShowCheckedModeBanner: false,
        // الـbuilder بيلف الـNavigator، فالـroute الجديد بيورث RTL كمان.
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
            key: hostKey,
            builder: (BuildContext context) {
              hostContext = context;
              return Scaffold(
                backgroundColor: const Color(0xFF0B141A),
                body: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: const <Widget>[
                    SizedBox(height: 120),
                    Padding(
                      padding: EdgeInsetsDirectional.only(start: Space.u16),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: _PreviewBubble(),
                      ),
                    ),
                  ],
                ),
              );
            },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Rect bubbleRect = tester.getRect(find.byKey(const Key('preview-bubble')).first);
    final Color accent = hostContext.colors.primary;

    unawaited(
      showMessageContextOverlay(
        context: hostContext,
        bubbleGlobalRect: bubbleRect,
        bubblePreview: const _PreviewBubble(),
        reactionPalette: const <String>[
          '👍',
          '❤️',
          '😂',
          '😮',
          '😢',
          '🙏',
          '🔥',
          '😍',
        ],
        selectedReactions: const <String>{},
        actions: MessageContextAction.buildStandardActions(
          isMine: true,
          hasText: true,
          isPinned: false,
          isStarred: false,
          createdAt: DateTime.now(),
          editWindowSeconds: 900,
          deleteEveryoneSeconds: 3600,
        ),
        accentColor: accent,
        onReactionSelected: (String _) {},
        onActionSelected: (String _) {},
      ),
    );
    await tester.pumpAndSettle();

    // الأرقام المقاسة من الشجرة المرسومة (مش من العين).
    final Rect drawnBubble =
        tester.getRect(find.byKey(const Key('preview-bubble')).last);
    final Rect plus = tester.getRect(find.byIcon(Icons.add));
    final Rect emoji = tester.getRect(find.text('👍'));
    // ignore: avoid_print
    print('MEASURE bubbleBottom=${drawnBubble.bottom} '
        'plusCenterY=${plus.center.dy} plusDiameter=${plus.width} '
        'emojiBox=${emoji.height} barTop=${plus.center.dy - MessageOverlayMetrics.reactionBarHeight / 2} '
        'gap=${(plus.center.dy - MessageOverlayMetrics.reactionBarHeight / 2) - drawnBubble.bottom}');

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/message_overlay_after.png'),
    );
  }, skip: !_fallbackArabic.existsSync());
}
