import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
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
      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.text('سارة'), findsOneWidget);
      expect(find.text('متصل الآن'), findsOneWidget);

      // الترتيب: الرجوع أقصى اليمين، والبحث/القائمة على الشمال.
      final back = tester.getCenter(find.byIcon(Icons.arrow_back));
      final name = tester.getCenter(find.text('سارة'));
      final search = tester.getCenter(find.byIcon(Icons.search));
      final more = tester.getCenter(find.byIcon(Icons.more_vert));
      expect(back.dx, greaterThan(name.dx));
      expect(name.dx, greaterThan(search.dx));
      expect(search.dx, greaterThan(more.dx));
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

    testWidgets('خط فاصل تحت الهيدر بارتفاع 1', (tester) async {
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
      // الفاصل لون ثابت وارتفاع 1 — بنتحقق من وجوده بلون الفاصل في الباليت.
      // الهيدر المشترك بيرسم الفاصل كحد سفلي (BorderSide) مش ColoredBox.
      final hasDivider = tester
          .widgetList<Container>(find.byType(Container))
          .any((c) {
        final d = c.decoration;
        if (d is! BoxDecoration) return false;
        final bottom = d.border?.bottom;
        return bottom != null &&
            bottom.color == AppChatColors.light.barDivider &&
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

      // مدة التحول بتيجي من إعداد الحركة مش من رقم في الشاشة.
      final switcher = tester.widget<AnimatedSwitcher>(
        find.byType(AnimatedSwitcher),
      );
      final motion = Theme.of(tester.element(find.byType(AnimatedSwitcher)))
          .extension<AppMotion>()!;
      expect(switcher.duration, motion.fast);

      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(repo.sent, hasLength(1));

      // بعد الإرسال الحقل فضي، فبيرجع المايك.
      expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    });

    testWidgets('الزر الدائري 44 ولونه من الباليت', (tester) async {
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
      // الموجة الذهبية: زر المايك/الإرسال بقى accentGold.
      expect(material.color, AppTheme.emeraldLight.accentGold);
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

      // الشريط: 4dp جوه الصبغة، بحواف مستديرة خفيفة، ولونه من الباليت.
      final quoteCard = find.byWidgetPredicate(
        (w) => w is ClipRRect && w.borderRadius == BorderRadius.circular(Radii.r10),
      );
      final bar = find.descendant(
        of: quoteCard,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Container &&
              (w.decoration as BoxDecoration?)?.color ==
                  AppTheme.emeraldLight.accentGold,
        ),
      );
      expect(bar, findsOneWidget);
      final barDecoration =
          tester.widget<Container>(bar).decoration! as BoxDecoration;
      expect(barDecoration.color, AppTheme.emeraldLight.accentGold);
      expect(barDecoration.borderRadius, BorderRadius.circular(Radii.r2));

      // الكارت نفسه مقصوص بـ ClipRRect بنصف قطر 4.
      final clipped = tester.widgetList<ClipRRect>(find.byType(ClipRRect)).any(
            (c) => c.borderRadius == BorderRadius.circular(Radii.r10),
          );
      expect(clipped, isTrue);

      // اسم المرسل في الاقتباس 13 عريض.
      final sender = tester
          .widgetList<Text>(find.byType(Text))
          .firstWhere((t) => t.style?.fontSize == ChatTypography.quoteSenderSize);
      expect(sender.style?.fontSize, ChatTypography.quoteSenderSize);
      expect(sender.style?.fontWeight, FontWeight.w600);

      // النص المقتبس سطر واحد بس مع «…».
      final quoted = tester
          .widgetList<Text>(find.byType(Text))
          .where(
            (t) =>
                t.style?.fontSize == ChatTypography.quoteBodySize &&
                t.maxLines == 1 &&
                t.overflow == TextOverflow.ellipsis,
          )
          .toList();
      expect(quoted, isNotEmpty);
      expect(quoted.first.maxLines, 1);
      expect(quoted.first.overflow, TextOverflow.ellipsis);

      // الشريط على يمين الكارت (أول عنصر في RTL).
      final card = find.byWidgetPredicate(
        (w) => w is ClipRRect && w.borderRadius == BorderRadius.circular(Radii.r10),
      );
      expect(tester.getCenter(bar).dx, greaterThan(tester.getCenter(card).dx));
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
      expect(decoration.color, AppChatColors.light.outgoingBubble);
      // المواصفة: إطار ذهبي رفيع حوالين الفقاعة.
      expect((decoration.border! as Border).top.color, AppTheme.emeraldLight.accentGoldBorder);
      final radius = decoration.borderRadius! as BorderRadiusDirectional;
      // استدارة موحّدة 12 على كل الحواف، والذيل 8×10 بيتحط بـCustomPaint
      // على الزاوية السفلية الخارجية (مش زاوية صغيرة في الـborder).
      // المواصفة: 18 لكل الزوايا ما عدا الزاوية السفلية من ناحية المرسل 4.
      expect(radius.topEnd, const Radius.circular(Radii.r18));
      expect(radius.topStart, const Radius.circular(Radii.r18));
      // الصادر بقى في بداية السطر (شمال في RTL) بعد تثبيت اتجاه الفقاعات،
      // فزاوية الذيل بقت bottomEnd مش bottomStart.
      expect(radius.bottomEnd, const Radius.circular(Radii.r4));
      expect(radius.bottomStart, const Radius.circular(Radii.r18));
      expect(bubble.constraints?.maxWidth, 390 * 0.78);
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
              RegExp(r'^\u2066?[\u0660-\u0669]{1,2}:[\u0660-\u0669]{2}\u2069?$')
                  .hasMatch(w.data ?? ''),
        ).first,
      );
      // مقاس الميتا اتقاس من واتساب العربي: 11–13sp، واتختار 13 عشان
      // يفضل مقروء على الفقاعة الخضرا.
      expect(time.style?.fontSize, 13);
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
      expect(find.text('رد على الرسالة'), findsOneWidget);
    });
  });
}

