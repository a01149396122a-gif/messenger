import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

ChatMessage replyMessage() => ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'me',
      content: 'جامد والله، ألف مبروك',
      createdAt: DateTime(2026, 12, 20, 10, 28),
      replyTo: 'm1',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('هيدر المحادثة', () {
    testWidgets('فيه رجوع وصورة واسم وحالة وبحث وقائمة بالترتيب RTL',
        (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك'),
          ],
        },
      );
      repo.lastSeen['friend'] = DateTime.now();
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.arrow_back), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.text('سارة'), findsOneWidget);
      expect(find.text('متصل الآن'), findsOneWidget);
      // البحث مش في الهيدر: واتساب بيحطّه في قائمة ⋮ (والبحث نفسه
      // متغطي في chat_search_bar_test من القائمة).
      expect(find.byIcon(Icons.search), findsNothing);

      // الترتيب: الرجوع أقصى اليمين، والاسم، والقائمة على الشمال.
      final back = tester.getCenter(find.byIcon(Icons.arrow_back));
      final name = tester.getCenter(find.text('سارة'));
      final more = tester.getCenter(find.byIcon(Icons.more_vert));
      expect(back.dx, greaterThan(name.dx));
      expect(name.dx, greaterThan(more.dx));
    });

    testWidgets('حالة «متصل الآن» بالأخضر', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      );
      repo.lastSeen['friend'] = DateTime.now();
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      final status = tester.widget<Text>(find.text('متصل الآن'));
      expect(
        status.style?.color,
        tester.element(find.text('متصل الآن')).colors.success,
      );
      expect(
        status.style?.fontSize,
        tester.element(find.text('متصل الآن')).typography.meta.fontSize,
      );
    });

    testWidgets('خط فاصل تحت الهيدر بلون وسمك التوكنز', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      final dividers = tester
          .widgetList<Container>(find.byType(Container))
          .where((c) => c.constraints == null)
          .toList();
      final expectedDivider =
          AppChatColors.of(tester.element(find.text('سارة'))).barDivider;
      // الهيدر المشترك بيرسم الفاصل كحد سفلي (BorderSide) مش ColoredBox.
      final hasDivider = tester
          .widgetList<Container>(find.byType(Container))
          .any((c) {
        final d = c.decoration;
        if (d is! BoxDecoration) return false;
        final bottom = d.border?.bottom;
        return bottom != null &&
            bottom.color == expectedDivider &&
            bottom.width == Sizes.dividerThickness;
      });
      expect(hasDivider, isTrue);
      expect(dividers, isNotEmpty);
    });
  });

  group('الزر المتحول', () {
    testWidgets('مايك والحقل فاضي، ويتحول لسهم إرسال أول ما يكتب حرف',
        (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
      expect(find.byIcon(Icons.send_rounded), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'أ');
      await tester.pump();

      expect(find.byIcon(Icons.send_rounded), findsOneWidget);

      // التحول نفسه هو اللي بنقيسه: الأيقونة بقت «إرسال» بمفتاحها.
      // الفحص القديم كان بيدوّر على `AnimatedSwitcher` — الودجت ده اتشال
      // من الكومبوزر، فالتست كان بيفشل بـ«No element» على تفصيلة تنفيذ
      // مش موجودة. (قاعدة «المدة من إعداد الحركة» محروس عليها في
      // design_lint_test.)
      expect(find.byKey(const ValueKey<String>('send')), findsOneWidget);
      expect(find.byKey(const ValueKey<String>('mic')), findsNothing);

      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(repo.sent, hasLength(1));

      // بعد الإرسال الحقل فضي، فبيرجع المايك.
      expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    });

    testWidgets('الزر الدائري 48 ولونه من الباليت', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      final material = tester.widget<Material>(
        find
            .ancestor(
              of: find.byIcon(Icons.mic_rounded),
              matching: find.byType(Material),
            )
            .first,
      );
      // لون الزر بيتبع الباليت المختارة (`sendBtnBg` = accent الباليت)،
      // مش ذهبي ثابت: الذهبي كان مربوط بالأكسنت زمان، ولما الأكسنت بقى
      // أخضر الزر بقى أخضر (`chat_composer_bar.dart`).
      expect(
        material.color,
        AppChatColors.of(tester.element(find.byIcon(Icons.mic_rounded)))
            .sendBtnBg,
      );
      final size = tester.getSize(
        find.ancestor(
          of: find.byIcon(Icons.mic_rounded),
          matching: find.byType(SizedBox),
        ).first,
      );
      expect(size.width, Sizes.touchTargetMin);
      expect(size.height, Sizes.touchTargetMin);
    });
  });

  group('كارت الاقتباس', () {
    testWidgets('شريط 4 على اليمين ونص سطر واحد بيتقصّر', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              content: 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            ),
            replyMessage(),
          ],
        },
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      // الكارت بقى `ChatReplyQuote` بتوكناته: الشريط والاسم بياخدوا لون
      // التمييز للاقتباس (`quoteOutBar` للصادر)، مش `accentGold` — ده كان
      // شكل قديم قبل توحيد ألوان الاقتباس مع الاسم.
      final quoteCard = find.byType(ChatReplyQuote).first;
      expect(find.byType(ChatReplyQuote), findsAtLeastNWidgets(1));
      final quoteColor =
          AppChatColors.of(tester.element(quoteCard)).quoteOutBar;
      // العرض من التوكن Space.u4 (4dp) — مقاس من لقطة المستخدم:
      // الشريط 11px على 1080 = 4.2dp. كان 3dp.
      final bar = find.descendant(
        of: quoteCard,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              (w.decoration as BoxDecoration?)?.color == quoteColor,
        ),
      );
      expect(bar, findsOneWidget);
      final barDecoration =
          tester.widget<Container>(bar).decoration! as BoxDecoration;
      expect(barDecoration.color, quoteColor);
      expect(barDecoration.borderRadius, BorderRadius.circular(Corners.small));
      expect(tester.getSize(bar).width, Space.u4);

      // الكارت نفسه مقصوص بـ ClipRRect بنصف قطر 8 (مقاس من اللقطة).
      final clipped = tester.widgetList<ClipRRect>(find.byType(ClipRRect)).any(
            (c) => c.borderRadius == BorderRadius.circular(Radii.r8),
          );
      expect(clipped, isTrue);

      // الاقتباس بيترسم بـ`Text.rich(chatTextSpan(...))`، فالستايل على
      // الـ`textSpan` مش على `Text.style`.
      TextStyle? spanStyle(Text t) {
        final InlineSpan? span = t.textSpan;
        return (span is TextSpan ? span.style : null) ?? t.style;
      }

      // اسم المرسل في الاقتباس 13 عريض.
      final sender = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere(
              (t) => spanStyle(t)?.fontSize == ChatTypography.quoteSenderSize);
      expect(spanStyle(sender)?.fontSize, ChatTypography.quoteSenderSize);
      expect(spanStyle(sender)?.fontWeight, FontWeight.w600);

      // النص المقتبس سطر واحد بس مع «…».
      final quoted = tester
          .widgetList<Text>(find.byType(Text))
          .where(
            (t) =>
                spanStyle(t)?.fontSize == ChatTypography.quoteBodySize &&
                t.maxLines == 1 &&
                t.overflow == TextOverflow.ellipsis,
          )
          .toList();
      expect(quoted, isNotEmpty);
      expect(quoted.first.maxLines, 1);
      expect(quoted.first.overflow, TextOverflow.ellipsis);

      // الشريط على يمين الكارت (أول عنصر في RTL).
      expect(tester.getCenter(bar).dx, greaterThan(tester.getCenter(quoteCard).dx));
    });
  });

  group('الفقاعات', () {
    testWidgets('أقصى عرض 78% وزاوية الذيل والزاوية الأساسية من التوكنز', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'وارد'),
            message(
              id: 'm2',
              chatId: 'chat-1',
              seq: 2,
              senderId: 'me',
              content: 'صادر',
            ),
          ],
        },
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      final bubble = tester.widget<Container>(
        find
            .ancestor(of: find.textContaining('صادر'), matching: find.byType(Container))
            .first,
      );
      final decoration = bubble.decoration! as BoxDecoration;
      // المواصفة الجديدة (واتساب): صفر حدود حوالين الفقاعة. الحد الرفيع
      // اللي كان هنا هو اللي بيدّي إحساس الـwireframe.
      expect(decoration.border, isNull);
      // والخلفية والزوايا والذيل بقوا مسار واحد في الرسّام
      // (_WhatsAppBubblePainter) — الـdecoration مش بيحمل لون ولا استدارة.
      expect(decoration.color, isNull);
      expect(decoration.borderRadius, isNull);
      final Iterable<CustomPaint> paints = tester.widgetList<CustomPaint>(
        find.descendant(
          of: find.byWidget(bubble),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(
        paints.any(
          (CustomPaint p) =>
              p.painter.runtimeType.toString().contains('WhatsAppBubblePainter'),
        ),
        isTrue,
        reason: 'الفقاعة لازم تترسم بالمسار المخصص مش decoration',
      );
      // واتساب ٢٠٢٦: مفيش ذيل خالص، والفقاعة مستطيل مستدير بـ12dp،
      // والعرض 80% من الشاشة. (كان 8dp + ذيل 8×13 قبل كده.)
      expect(Radii.bubble, 12);
      expect(Sizes.messageMaxWidthFraction, 0.80);
      expect(
        bubble.constraints?.maxWidth,
        390 * Sizes.messageMaxWidthFraction,
      );
    });

    testWidgets('الوقت جوه الفقاعة بأرقام بعرض متساوٍ', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'وارد'),
          ],
        },
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      final time = tester.widget<Text>(
        find.byWidgetPredicate(
          (w) =>
              w is Text &&
              // نظام ١٢ ساعة مع ص/م زي واتساب العربي: «١٠:٢٠ ص» أو «١:١٥ م».
              RegExp(r'^\u2066?[\u0660-\u0669]{1,2}:[\u0660-\u0669]{2} [صم]\u2069?$')
                  .hasMatch(w.data ?? ''),
        ).first,
      );
      // مقاس الميتا اتقاس من واتساب العربي: 11–13sp، واتختار 13 عشان
      // يفضل مقروء على الفقاعة الخضرا.
      expect(time.style?.fontSize, ChatTypography.timeSize);
      expect(time.style?.fontFeatures, contains(ChatTypography.tabular));
    });
  });

  group('قائمة الرسالة على الديسكتوب', () {
    testWidgets('كليك يمين بيفتح قائمة الرسالة', (tester) async {
      final repo = FakeRepository(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'افتحني'),
          ],
        },
      );
      await tester.pumpWidget(chatApp(repo, directChat()));
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('افتحني'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      // القائمة فيها «رد على الرسالة» على الأقل.
      // الأكشن بقى أيقونة بتلميح، مش بند نصّي (شريط الأكشن الجديد).
      expect(find.byTooltip('رد على الرسالة'), findsOneWidget);
    });
  });
}

