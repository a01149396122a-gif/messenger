import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_text_bubble.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// حارس تخطيط الميتا: الوقت والتكات لازم يقعدوا في زاوية الفقاعة
/// النهائية (نهاية السطر السفلي) وما يركبوش على الكلام.
///
/// الحالة اللي اتكسرت: فقاعة رد باقتباس أعرض من النص — الفقاعة كانت
/// بتتوسّع للاقتباس والنص بيفضل بعرضه، فالوقت كان بيتحسب على عرض النص
/// ويعوم في وسط الفقاعة. الاختبار بيقيس المستطيلات الفعلية بعد الرسم.

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat() => const ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: 'amr',
          displayName: 'عمرو',
        ),
      ],
    );

FakeRepository _repo() {
  final DateTime at = DateTime(2026, 12, 23, 9, 20);
  return FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: 'chat-1',
          seq: 1,
          senderId: 'friend',
          content: 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
          createdAt: at.subtract(const Duration(minutes: 3)),
        ),
        // نص قصير + اقتباس أعرض منه: الحالة اللي كانت بتكسر.
        ChatMessage(
          id: 'm2',
          chatId: 'chat-1',
          seq: 2,
          senderId: 'friend',
          content: 'تمام',
          createdAt: at,
          replyTo: 'm1',
        ),
        // رسالة عادية سطر واحد: الوقت لازم يقعد جنب آخر كلمة.
        ChatMessage(
          id: 'm3',
          chatId: 'chat-1',
          seq: 3,
          senderId: 'friend',
          content: 'هتيجي القعدة النهاردة؟',
          createdAt: at.add(const Duration(minutes: 1)),
        ),
      ],
    },
  );
}

Future<void> _loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final FontLoader loader = FontLoader(family);
    for (final String path in files) {
      final File file = File(path);
      if (!file.existsSync()) continue;
      loader.addFont(
        Future<ByteData>.value(
          ByteData.view(Uint8List.fromList(file.readAsBytesSync()).buffer),
        ),
      );
    }
    await loader.load();
  }

  await load('Cairo', <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]);
  await load('Roboto', <String>['assets/fonts/cairo/Cairo-Regular.ttf']);
  // خط المحادثة الحقيقي في التطبيق: من غيره القياس بيرجع لمقاييس خط
  // بديل والوقت بيطلع مركّب على آخر كلمة (عيب في بيئة الاختبار مش في
  // الشاشة).
  await load('NotoSansArabic', <String>[
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf',
  ]);
  await load('NotoNaskhArabic', <String>[
    'assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf',
  ]);
}

/// مدى الحروف الفعلي المرسوم (مش عرض الصندوق): من صناديق التحديد في
/// الـRenderParagraph. عرض الصندوق بيساوي عرض الفقاعة، فالحكم على
/// «الوقت بيركب على الكلام» لازم يكون على الحروف نفسها.
Rect _glyphRect(WidgetTester tester, Finder text) {
  final RenderParagraph para =
      tester.renderObject<RenderParagraph>(find.byWidget(text.evaluate().first.widget));
  String plain = para.text.toPlainText();
  // المساحة اللي بيحجزها الوقت مش حروف: آخر عنصر في النص هو WidgetSpan
  // فاضي (U+FFFC) عرضه بعرض الوقت بالظبط. لو حسبة "الحروف" ضمّته، تبقى
  // بتقيس مكان الوقت نفسه وتقول إنه راكب على الكلام — وده مش قياس صح.
  while (plain.isNotEmpty && plain.codeUnitAt(plain.length - 1) == 0xFFFC) {
    plain = plain.substring(0, plain.length - 1);
  }
  final List<TextBox> boxes = para.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: plain.length),
  );
  final Offset origin = tester.getTopLeft(find.byWidget(text.evaluate().first.widget));
  double left = double.infinity;
  double right = -double.infinity;
  double top = double.infinity;
  double bottom = -double.infinity;
  for (final TextBox b in boxes) {
    if (b.left < left) left = b.left;
    if (b.right > right) right = b.right;
    if (b.top < top) top = b.top;
    if (b.bottom > bottom) bottom = b.bottom;
  }
  return Rect.fromLTRB(origin.dx + left, origin.dy + top, origin.dx + right, origin.dy + bottom);
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  Future<void> pumpChat(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: ChatScreen(repository: _repo(), me: _me, chat: _chat()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('فقاعة الرد: الميتا في زاوية الفقاعة السفلية مش في وسطها',
      (WidgetTester tester) async {
    await pumpChat(tester);

    // فقاعة الرد: النص «تمام» جوه ChatTextBubble، والاقتباس فوقه.
    final Finder replyText = find.textContaining('تمام', findRichText: true);
    expect(replyText, findsOneWidget);
    final Finder replyBubble =
        find.ancestor(of: replyText, matching: find.byType(ChatTextBubble));
    expect(replyBubble, findsOneWidget);

    final Finder meta = find.descendant(
      of: replyBubble,
      matching: find.textContaining('٩:٢٠'),
    );
    expect(meta, findsOneWidget);

    final Rect bubbleRect = tester.getRect(replyBubble);
    final Rect metaRect = tester.getRect(meta);

    // RTL: نهاية السطر = الشمال.
    expect(
      (metaRect.left - bubbleRect.left).abs() <= 1.5,
      isTrue,
      reason: 'الميتا لازم تتثبّت على حرف الفقاعة الشمال (زاوية النهاية '
          'السفلية). الفقاعة ${bubbleRect.left}..${bubbleRect.right} '
          'والميتا ${metaRect.left}..${metaRect.right}',
    );
    // ما تركبش على الكلام: الحروف على اليمين، والميتا على الشمال.
    final Rect glyphs = _glyphRect(tester, replyText);
    expect(
      metaRect.right <= glyphs.left + 0.5,
      isTrue,
      reason: 'الميتا بتركب على النص: الحروف ${glyphs.left}..${glyphs.right} '
          'والميتا ${metaRect.left}..${metaRect.right}',
    );
  });

  testWidgets('رسالة عادية: الوقت في آخر سطر مش سطر لوحده',
      (WidgetTester tester) async {
    await pumpChat(tester);

    final Finder text = find.textContaining('هتيجي القعدة النهاردة؟', findRichText: true);
    expect(text, findsOneWidget);
    final Finder bubble =
        find.ancestor(of: text, matching: find.byType(ChatTextBubble));
    final Finder meta =
        find.descendant(of: bubble, matching: find.textContaining('٩:٢١'));
    expect(meta, findsOneWidget);

    final Rect glyphs = _glyphRect(tester, text);
    final Rect metaRect = tester.getRect(meta);
    final Rect bubbleRect = tester.getRect(bubble);

    // جنب آخر كلمة على نفس السطر: الحروف ما تتغطاش بالوقت، والوقت في نفس
    // صف السطر الأخير (مش سطر لوحده تحته).
    expect(
      metaRect.right <= glyphs.left + 0.5,
      isTrue,
      reason: 'الميتا بتركب على النص: الحروف ${glyphs.left}..${glyphs.right} '
          'والميتا ${metaRect.left}..${metaRect.right}',
    );
    expect(
      metaRect.top >= glyphs.top - 0.5 && metaRect.top < glyphs.bottom,
      isTrue,
      reason: 'الميتا نزلت سطر لوحده بدل ما تقعد جنب آخر كلمة: '
          'الحروف ${glyphs.top}..${glyphs.bottom} '
          'والميتا ${metaRect.top}..${metaRect.bottom}',
    );
    // الوقت بينزل 2dp تحت خط أساس آخر سطر (مقاس من لقطة المستخدم)،
    // والنزول ده جوه حشوة الفقاعة فمش بيطوّلها. بنقيس الإزاحة نفسها من
    // الشجرة، لأن مستطيل النص بيشيل نازل السطر فالفرق بين المستطيلين
    // مش بيفرّق بين 0 و2.
    final Positioned metaSlot = tester.widget<Positioned>(
      find.ancestor(
        of: meta,
        matching: find.byType(Positioned),
      ).first,
    );
    expect(
      metaSlot.bottom,
      -ChatTypography.timeBaselineOffset,
      reason: 'الوقت مش نازل ${ChatTypography.timeBaselineOffset}dp '
          'تحت آخر سطر (الإزاحة ${metaSlot.bottom})',
    );

    // والفقاعة نفسها مش أوسع من اللازم: الحروف + الوقت بس.
    expect(
      bubbleRect.width < 412 * 0.80,
      isTrue,
      reason: 'فقاعة رسالة قصيرة أخدت أقصى عرض: ${bubbleRect.width}',
    );
  });
}
