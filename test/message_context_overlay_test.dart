import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';

/// قائمة الضغط المطوّل: نوافذ السيرفر، الإيموجي، والاتجاه.
///
/// الودجت ده مش بيتغطّى بلقطات هنا (اللقطات بتتقارن على جهاز واحد بعينه)،
/// فبنقيس الإحداثيات نفسها: القائمة بتتحاذى مع حرف الفقاعة في العربي
/// والشمال في الإنجليزي، وشريط الإيموجي فوقها.
Widget _host({
  required TextDirection direction,
  required void Function(String id) onAction,
  List<String> palette = const <String>['❤️', '👍'],
  Rect bubble = const Rect.fromLTRB(40, 300, 200, 360),
  List<MessageContextAction>? actions,
}) {
  final ThemeData base = AppTheme.light();
  return MaterialApp(
    theme: base.copyWith(
      extensions: <ThemeExtension<dynamic>>[AppChatColors.light],
    ),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: direction,
      child: child ?? const SizedBox.shrink(),
    ),
    home: Builder(
      builder: (BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showMessageContextOverlay(
              context: context,
              bubbleGlobalRect: bubble,
              bubblePreview: const SizedBox.shrink(),
              reactionPalette: palette,
              selectedReactions: const <String>{},
              actions: actions ??
                  MessageContextAction.buildStandardActions(
                    isMine: true,
                    hasText: true,
                    isPinned: false,
                    isStarred: false,
                    createdAt: DateTime.now(),
                    editWindowSeconds: 900,
                    deleteEveryoneSeconds: 3600,
                  ),
              accentColor: context.colors.primary,
              hapticsEnabled: false,
              onReactionSelected: (String _) {},
              onActionSelected: onAction,
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ),
  );
}

List<String> _ids(List<MessageContextAction> actions) =>
    actions.map((MessageContextAction a) => a.id).toList();

void main() {
  group('buildStandardActions', () {
    final DateTime created = DateTime(2026, 12, 23, 12);

    List<MessageContextAction> build({
      required int ageSeconds,
      bool isMine = true,
      bool hasText = true,
      bool isDeleted = false,
      bool canDeleteOther = false,
      bool canPin = true,
    }) {
      return MessageContextAction.buildStandardActions(
        isMine: isMine,
        hasText: hasText,
        isPinned: false,
        isStarred: false,
        createdAt: created,
        now: created.add(Duration(seconds: ageSeconds)),
        editWindowSeconds: 900,
        deleteEveryoneSeconds: 3600,
        isDeleted: isDeleted,
        canDeleteOther: canDeleteOther,
        canPin: canPin,
      );
    }

    test('رسالتي الجديدة: تعديل وحذف موجودين', () {
      final List<String> ids = _ids(build(ageSeconds: 10));
      expect(ids, contains(MessageContextAction.idEdit));
      expect(ids, contains(MessageContextAction.idDelete));
    });

    test('التعديل بيختفي عند نافذة السيرفر بالظبط (٩٠٠ ثانية)', () {
      expect(
        _ids(build(ageSeconds: 899)),
        contains(MessageContextAction.idEdit),
        reason: 'قبل النافذة بثانية واحدة لسه مسموح',
      );
      expect(
        _ids(build(ageSeconds: 900)),
        isNot(contains(MessageContextAction.idEdit)),
        reason: 'عند الثانية ٩٠٠ النافذة قفلت',
      );
    });

    test('حذف للجميع بيختفي عند ٣٦٠٠ ثانية والتعديل قبله', () {
      final List<String> late = _ids(build(ageSeconds: 3600));
      expect(late, isNot(contains(MessageContextAction.idDelete)));
      expect(late, isNot(contains(MessageContextAction.idEdit)));
      expect(
        _ids(build(ageSeconds: 3599)),
        contains(MessageContextAction.idDelete),
      );
    });

    test('رسالة حد تاني: مفيش تعديل ولا حذف للجميع', () {
      final List<String> ids = _ids(build(ageSeconds: 10, isMine: false));
      expect(ids, isNot(contains(MessageContextAction.idEdit)));
      expect(ids, isNot(contains(MessageContextAction.idDelete)));
    });

    test('مشرف الجروب بيمسح رسالة حد تاني (سلطة، مش نافذة)', () {
      final List<String> ids = _ids(
        build(ageSeconds: 999999, isMine: false, canDeleteOther: true),
      );
      expect(ids, contains(MessageContextAction.idDelete));
      expect(ids, isNot(contains(MessageContextAction.idEdit)));
    });

    test('رسالة من غير نص: مفيش تعديل ولا نسخ', () {
      final List<String> ids = _ids(build(ageSeconds: 10, hasText: false));
      expect(ids, isNot(contains(MessageContextAction.idEdit)));
      expect(ids, isNot(contains(MessageContextAction.idCopy)));
    });

    test('الرسالة المحذوفة: الأفعال اللي بتشتغل على محتوى بتغيب', () {
      final List<String> ids = _ids(build(ageSeconds: 10, isDeleted: true));
      expect(ids, isNot(contains(MessageContextAction.idEdit)));
      expect(ids, isNot(contains(MessageContextAction.idCopy)));
      expect(ids, isNot(contains(MessageContextAction.idForward)));
      expect(ids, contains(MessageContextAction.idReply));
    });

    test('ساعة الجهاز ورا السيرفر ما بتطفيش التعديل', () {
      expect(
        _ids(build(ageSeconds: -3600)),
        contains(MessageContextAction.idEdit),
      );
    });
  });

  group('MessageContextOverlayConfig', () {
    test('بيقرا حمولة السيرفر', () {
      final MessageContextOverlayConfig config =
          MessageContextOverlayConfig.fromRemoteLimits(<String, dynamic>{
        'max_reaction_emojis': <dynamic>['🔥', '👑'],
        'edit_window_seconds': 60,
        'delete_everyone_seconds': 120,
      });
      expect(config.reactionPalette, <String>['🔥', '👑']);
      expect(config.editWindowSeconds, 60);
      expect(config.deleteEveryoneSeconds, 120);
    });

    test('حمولة ناقصة أو غلط بترجع لقيم السيرفر الافتراضية', () {
      final MessageContextOverlayConfig config =
          MessageContextOverlayConfig.fromRemoteLimits(<String, dynamic>{
        'max_reaction_emojis': 'مش ليستة',
        'edit_window_seconds': 0,
        'delete_everyone_seconds': -5,
      });
      expect(config.reactionPalette,
          MessageContextOverlayConfig.serverDefaults.reactionPalette);
      expect(config.editWindowSeconds, 900);
      expect(config.deleteEveryoneSeconds, 3600);
    });

    test('مفيش حمولة خالص: القيم الافتراضية', () {
      expect(
        MessageContextOverlayConfig.fromRemoteLimits(null).editWindowSeconds,
        MessageContextOverlayConfig.serverDefaults.editWindowSeconds,
      );
    });
  });

  group('الرسم', () {
    testWidgets('عربي: القائمة متحاذية مع حرف الفقاعة اليمين',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(
        direction: TextDirection.rtl,
        onAction: (String _) {},
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      final Rect copy = tester.getRect(find.text('انسخ النص'));
      final Rect emoji = tester.getRect(find.text('❤️'));
      expect(copy.top, greaterThan(emoji.bottom),
          reason: 'شريط الإيموجي فوق قائمة الأفعال');
      // القائمة ٢٣٦ وعرض الشاشة ٣٩٠: الهامش ١٤ من اليمين، والفقاعة بتبدأ
      // عند ٤٠... فالقائمة بتتقص عند الهامش الأيمن.
      expect(copy.right, lessThanOrEqualTo(390 - 14 + 0.5));
      expect(copy.right, greaterThan(390 / 2),
          reason: 'القائمة على ناحية البداية (يمين) في العربي');
    });

    testWidgets('إنجليزي: القائمة على ناحية البداية (شمال)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(
        direction: TextDirection.ltr,
        onAction: (String _) {},
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      final Rect copy = tester.getRect(find.text('انسخ النص'));
      expect(copy.left, lessThan(390 / 2),
          reason: 'القائمة على ناحية البداية (شمال) في الإنجليزي');
    });

    testWidgets('الفقاعة المرفوعة بترجع في مكانها بالظبط',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const Rect bubble = Rect.fromLTRB(40, 300, 200, 360);
      await tester.pumpWidget(_host(
        direction: TextDirection.rtl,
        onAction: (String _) {},
        bubble: bubble,
        actions: <MessageContextAction>[
          const MessageContextAction(
            id: MessageContextAction.idCopy,
            label: 'انسخ النص',
            icon: Icons.copy_all_rounded,
          ),
        ],
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      // المعاينة فاضية في الهارنس، فبنسأل عن الـPositioned بتاعها من
      // مكان القائمة: القائمة لازم تبدأ تحت الفقاعة بـgap.
      final Rect copy = tester.getRect(find.text('انسخ النص'));
      expect(copy.top, greaterThan(bubble.bottom));
    });

    testWidgets('الضغط على فعل بيرجّع المعرّف بتاعه',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? picked;
      await tester.pumpWidget(_host(
        direction: TextDirection.rtl,
        onAction: (String id) => picked = id,
        actions: <MessageContextAction>[
          const MessageContextAction(
            id: MessageContextAction.idReply,
            label: 'رد على الرسالة',
            icon: Icons.reply_outlined,
          ),
        ],
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('رد على الرسالة'));
      await tester.pumpAndSettle();

      expect(picked, MessageContextAction.idReply);
      expect(find.text('رد على الرسالة'), findsNothing,
          reason: 'القائمة اتقفلت بعد الاختيار');
    });

    testWidgets('الضغط على الفراغ بيقفل القائمة من غير فعل',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? picked;
      await tester.pumpWidget(_host(
        direction: TextDirection.rtl,
        onAction: (String id) => picked = id,
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(8, 40));
      await tester.pumpAndSettle();

      expect(picked, isNull);
      expect(find.text('انسخ النص'), findsNothing);
    });

    testWidgets('شريط الإيموجي بيختفي لو القائمة فاضية',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_host(
        direction: TextDirection.rtl,
        onAction: (String _) {},
        palette: const <String>[],
      ));
      await tester.tap(find.text('افتح'));
      await tester.pumpAndSettle();

      expect(find.text('❤️'), findsNothing);
      expect(find.text('انسخ النص'), findsOneWidget);
    });
  });
}
