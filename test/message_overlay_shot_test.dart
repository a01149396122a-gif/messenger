import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_context_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// لقطة شاشة لقائمة الرسالة المطوّلة على مقاس ٤١٢، عربي (RTL)، وثيم غامق.
///
/// الشاشة اللي تحت القائمة هي `ChatScreen` الحقيقية بمحادثة حقيقية — مش
/// خلفية مصطنعة. الرسالة المختارة بتتقاس من الـRenderBox بتاعها في الشجرة
/// المرسومة، فالقائمة بتفتح على مكانها الفعلي في المحادثة.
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

Future<void> _loadFonts() async {
  final File iconFile = File('${_sdkFonts}/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }

  // خط الإيموجي: مش في الريبو (مش من حقنا نشحنه)، وبيتقرا من /tmp/fonts.
  // من غيره الإيموجي بيطلع مربعات فاضية في اللقطة.
  final File emoji = File('/tmp/fonts/Emoji.ttf');

  // خط الواجهة المشحون: Cairo.
  final FontLoader cairo = FontLoader('Cairo');
  for (final String weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final File file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (emoji.existsSync()) {
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(emoji.readAsBytesSync().buffer)),
    );
  }
  await cairo.load();

  // عيلة الإيموجي لوحدها كمان: شريط الرياكشن بيرسمها من عيلة النص،
  // والـfallback بيوصلها من الثيم.
  if (emoji.existsSync()) {
    final FontLoader emojiFamily = FontLoader('Emoji');
    emojiFamily.addFont(
      Future<ByteData>.value(ByteData.view(emoji.readAsBytesSync().buffer)),
    );
    await emojiFamily.load();
  }

  // خط شاشة المحادثة المشحون: Noto Naskh Arabic.
  final File naskh = File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (naskh.existsSync()) {
    final FontLoader loader = FontLoader('NotoSansArabic');
    loader.addFont(
      Future<ByteData>.value(ByteData.view(naskh.readAsBytesSync().buffer)),
    );
    if (emoji.existsSync()) {
      loader.addFont(
        Future<ByteData>.value(ByteData.view(emoji.readAsBytesSync().buffer)),
      );
    }
    await loader.load();
  }
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary _chatSummary() => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 16,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
          avatarUrl: avatarWoman1,
        ),
      ],
      lastMessageText: 'أنا جاي بعد شوية',
      lastMessageAt: DateTime(2026, 12, 20, 10, 40),
    );

/// محادثة كاملة: رسايل فوق الرسالة المختارة ورسايل تحتها، فالقائمة بتفتح
/// على الشات نفسه مش على فراغ.
FakeRepository _chatRepo() {
  final DateTime base = DateTime(2026, 12, 20, 10, 24);
  const List<(String, String)> script = <(String, String)>[
    ('m1', 'friend|إزيك يا عبدالله، أخبار الشغل إيه؟'),
    ('m2', 'me|الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح'),
    ('m3', 'friend|جامد والله، ألف مبروك'),
    ('m4', 'me|ربنا يكرمك. هتيجي القعدة بكره؟'),
    ('m5', 'friend|أكيد، نتقابل بكره الساعة ٧'),
    ('m6', 'me|تمام، خلاص'),
    ('m7', 'friend|بس خليها ٨ عشان الشغل'),
    ('m8', 'me|ماشي، ٨ أحسن'),
    ('m9', 'me|يب اليوم خلصت الامتحانات'),
    ('m10', 'friend|مبروك يا بطل، تعال احتفل'),
    ('m11', 'me|هحاول أخلص الشغل بدري'),
    ('m12', 'friend|لو اتأخرت مش مشكلة، أنا فاضية'),
    ('m13', 'me|تمام، هبلغك قبل ما أطلع'),
    ('m14', 'friend|متنساش تجيب الحاجة اللي قلتلي عليها'),
    ('m15', 'me|مش هنساها'),
    ('m16', 'friend|أنا جاي بعد شوية'),
  ];
  final List<ChatMessage> messages = <ChatMessage>[];
  for (int i = 0; i < script.length; i++) {
    final (String id, String raw) = script[i];
    final int bar = raw.indexOf('|');
    messages.add(
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: i + 1,
        senderId: raw.substring(0, bar),
        content: raw.substring(bar + 1),
        createdAt: base.add(Duration(minutes: i)),
      ),
    );
  }
  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chatSummary()],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );
  repo.lastSeen['friend'] = DateTime(2026, 12, 20, 10, 42);
  repo.readCeiling = 16;
  return repo;
}

/// الفقاعة المرفوعة — نفس شكل فقاعة الشات، بنفس المقاس اللي اتقاس من
/// الشجرة. الودجت بتاعت القائمة بتاخد مقاسها من [bubbleGlobalRect]،
/// فالمعاينة بتترسم على قد الفقاعة بالظبط.
class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({required this.text, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    return Container(
      key: const Key('preview-bubble'),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsetsDirectional.only(
        start: Space.u12,
        end: Space.u12,
        top: Space.u6,
        bottom: Space.u6,
      ),
      decoration: BoxDecoration(
        color: mine ? c.outgoingBubble : c.incomingBubble,
        borderRadius: BorderRadius.circular(Radii.r12),
      ),
      child: Text(
        text,
        textDirection: TextDirection.rtl,
        style: TextStyle(
          fontFamily: 'NotoSansArabic',
          color: mine ? c.outgoingText : c.incomingText,
          fontSize: 16,
          height: 1.5,
        ),
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(mockRecordChannel);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  testWidgets('overlay 412 RTL dark over the real chat', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    // شريط حالة حقيقي (٢٤ على أندرويد): من غيره الشريط بيلزق في الحرف
    // واللقطة بتوري وضع مش موجود على أي جهاز.
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.reset);

    await preloadAvatarImages(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark().copyWith(
          textTheme: AppTheme.dark().textTheme.apply(
            fontFamilyFallback: const <String>['Emoji'],
          ),
        ),
        debugShowCheckedModeBanner: false,
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: ChatScreen(
          repository: _chatRepo(),
          me: _me,
          chat: _chatSummary(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // الرسالة المختارة: من نص المحادثة، وفوقها وتحتها رسايل.
    final Finder target = find.byKey(const ValueKey<String>('enter-m9'));
    expect(target, findsOneWidget);
    final Rect bubbleRect = tester.getRect(target);
    final BuildContext bubbleContext = tester.element(target);

    final List<MessageContextAction> actions =
        MessageContextAction.buildStandardActions(
      isMine: true,
      hasText: true,
      isPinned: false,
      isStarred: false,
      createdAt: DateTime.now(),
      editWindowSeconds: 900,
      deleteEveryoneSeconds: 3600,
    );

    unawaited(
      showMessageContextOverlay(
        context: bubbleContext,
        bubbleGlobalRect: bubbleRect,
        bubblePreview: const _PreviewBubble(
          text: 'يب اليوم خلصت الامتحانات',
          mine: true,
        ),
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
        actions: actions,
        accentColor: bubbleContext.colors.primary,
        onReactionSelected: (String _) {},
        onActionSelected: (String _) {},
      ),
    );
    await tester.pumpAndSettle();

    final Rect drawnBubble =
        tester.getRect(find.byKey(const Key('preview-bubble')));
    final Rect back = tester.getRect(find.byIcon(Icons.arrow_back).last);
    final Rect plus = tester.getRect(find.byIcon(Icons.add));
    final double barTop =
        plus.center.dy - MessageOverlayMetrics.reactionBarHeight / 2;
    // ignore: avoid_print
    print(
      'MEASURE source=${bubbleRect.left.toStringAsFixed(1)},'
      '${bubbleRect.top.toStringAsFixed(1)},'
      '${bubbleRect.width.toStringAsFixed(1)}x'
      '${bubbleRect.height.toStringAsFixed(1)} '
      'drawn=${drawnBubble.left.toStringAsFixed(1)},'
      '${drawnBubble.top.toStringAsFixed(1)},'
      '${drawnBubble.width.toStringAsFixed(1)}x'
      '${drawnBubble.height.toStringAsFixed(1)} '
      'backIconTop=${back.top.toStringAsFixed(1)} '
      'barTop=${barTop.toStringAsFixed(1)} '
      'barHeight=${MessageOverlayMetrics.reactionBarHeight} '
      'gap=${(barTop - drawnBubble.bottom).toStringAsFixed(1)} '
      'plusDiameter=${plus.width.toStringAsFixed(1)}',
    );

    // ترتيب أيقونات الشريط من الشجرة المرسومة: الأعلى في الإحداثي x هو
    // الأقرب لسهم الرجوع في العربي. الأيقونة بتتعرف من كود الحرف بتاعها،
    // مش من شكلها في اللقطة.
    final Map<int, String> idByCode = <int, String>{
      for (final MessageContextAction a in actions) a.icon.codePoint: a.id,
    };
    final List<(double, String)> hits = <(double, String)>[];
    for (final Element e in find.byType(Icon).evaluate()) {
      final Icon w = e.widget as Icon;
      final String? id = idByCode[w.icon?.codePoint ?? -1];
      if (id == null) continue;
      final RenderBox box = e.renderObject! as RenderBox;
      hits.add((box.localToGlobal(Offset.zero).dx, id));
    }
    hits.sort(((double, String) a, (double, String) b) => b.$1.compareTo(a.$1));
    // ignore: avoid_print
    print(
      'BAR_ORDER right-to-left: '
      '${hits.map(((double, String) r) => r.$2).join(" | ")}',
    );

    // الفقاعة المرفوعة في مكانها بالظبط: نفس الـRenderBox اللي اتقاس من
    // الشات، مش إزاحة ثابتة.
    expect(drawnBubble.left, closeTo(bubbleRect.left, 0.5));
    expect(drawnBubble.top, closeTo(bubbleRect.top, 0.5));
    expect(drawnBubble.width, closeTo(bubbleRect.width, 0.5));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/message_overlay_after.png'),
    );
  });
}
