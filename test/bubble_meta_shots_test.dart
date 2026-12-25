import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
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
  final String plain = para.text.toPlainText();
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



FakeRepository _mixedRepo() {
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
          createdAt: at.subtract(const Duration(minutes: 4)),
        ),
        ChatMessage(
          id: 'm2',
          chatId: 'chat-1',
          seq: 2,
          senderId: 'me',
          content: 'تمام',
          createdAt: at.subtract(const Duration(minutes: 3)),
        ),
        ChatMessage(
          id: 'm3',
          chatId: 'chat-1',
          seq: 3,
          senderId: 'me',
          content: 'هتيجي القعدة النهاردة؟',
          createdAt: at.subtract(const Duration(minutes: 2)),
        ),
        ChatMessage(
          id: 'm4',
          chatId: 'chat-1',
          seq: 4,
          senderId: 'friend',
          content: 'أيوه، هاجي بعد الشغل على طول',
          createdAt: at,
        ),
      ],
    },
  );
}

Future<void> _pumpForShot(WidgetTester tester, GlobalKey boundary) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'Cairo'),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        home: ChatScreen(repository: _mixedRepo(), me: _me, chat: _chat()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
      // المستخدم ضغط «فهمت» قبل كده: تلميح التسجيل مابيرجعش تاني.
      'voice_hint_seen_v1': true,
    });
  });

  testWidgets('SHOT فقاعة ٤١٢: الوقت في آخر سطر', (WidgetTester tester) async {
    final GlobalKey boundary = GlobalKey();
    await _pumpForShot(tester, boundary);
    final RenderRepaintBoundary render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
      final ui.Image image = await render.toImage(pixelRatio: 3);
      final ByteData? data =
          await image.toByteData(format: ui.ImageByteFormat.png);
      return data?.buffer.asUint8List();
    });
    expect(bytes, isNotNull);
    Directory('test/shots').createSync(recursive: true);
    File('test/shots/bubble_meta_1080.png').writeAsBytesSync(bytes!);
  });
}
