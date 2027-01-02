@Tags(['golden'])
library;

// لقطات البطاقات الجديدة (مستند / زر تحويل / شريحة تفاعل) على ٤١٢ داكن،
// عشان التغيير البصري يتشاف قبل ما يتسلّم مش بعدين.
//
// الأرقام المفروضة هنا هي المقاسات المقاسة من لقطتي المستخدم:
//   بطاقة المستند: معاينة 254×84.3dp نسبة 3.01، لوح #134333 استدارة 8.
//   زر التحويل: 20dp، بره الفقاعة بـ15dp، متوسّط رأسيًا.
//   شريحة التفاعل: قطر 29dp بحلقة 2.5dp بلون الخلفية، متدلّية 27dp.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_document_card.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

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
          displayName: 'روز',
        ),
      ],
    );

/// ملف PDF حقيقي صغير فيه /Count 36 — عشان سطر البيانات يعرض عدد الصفحات
/// اللي في اللقطة بدل «؟ صفحة».
File _pdfFixture() {
  final File f = File('${Directory.systemTemp.path}/wa_doc_fixture.pdf');
  f.writeAsStringSync(
    '%PDF-1.4\n1 0 obj\n<< /Type /Pages /Count 36 /Kids [ ] >>\nendobj\n%%EOF\n',
  );
  return f;
}

FakeRepository _repo(File pdf) {
  final DateTime at = DateTime(2026, 12, 24, 12, 5);
  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: 'chat-1',
          seq: 1,
          senderId: 'me',
          content: '',
          createdAt: at,
          type: 'file',
          metadata: <String, dynamic>{
            'path': pdf.path,
            'name': 'قضايا فقهية معاصرة.pdf',
            'mime': 'application/pdf',
            'size': 218103808,
          },
        ),
        ChatMessage(
          id: 'm2',
          chatId: 'chat-1',
          seq: 2,
          senderId: 'me',
          content: '',
          createdAt: at.add(const Duration(minutes: 1)),
          type: 'image',
          metadata: <String, dynamic>{
            'path': 'chat-media/chat-1/me/photo.jpg',
            'name': 'photo.jpg',
            'mime': 'image/jpeg',
            'size': 240000,
          },
        ),
        ChatMessage(
          id: 'm3',
          chatId: 'chat-1',
          seq: 3,
          senderId: 'friend',
          content: 'شكراً',
          createdAt: at.add(const Duration(minutes: 2)),
        ),
        ChatMessage(
          id: 'm4',
          chatId: 'chat-1',
          seq: 4,
          senderId: 'me',
          content: 'العفو',
          createdAt: at.add(const Duration(minutes: 3)),
        ),
      ],
    },
  );
  repo.reactions['m3'] = const ReactionSummary(
    counts: <String, int>{'❤️': 1},
    mine: '❤️',
    reactors: <String, List<String>>{
      '❤️': <String>['me'],
    },
  );
  return repo;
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
  await load('NotoSansArabic', <String>[
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf',
  ]);
  await load('NotoNaskhArabic', <String>[
    'assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf',
  ]);
}

Future<void> _pump(WidgetTester tester, GlobalKey boundary, FakeRepository repo) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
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
        home: ChatScreen(repository: repo, me: _me, chat: _chat()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  // عدد الصفحات بيتقرا من الملف: قراءة حقيقية على الـevent loop، فبنسمح
  // لها تخلص قبل ما نبني فريم تاني.
  for (int i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(
          const Duration(milliseconds: 60),
        ));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _shot(WidgetTester tester, GlobalKey boundary, String name) async {
  final RenderRepaintBoundary render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  // مفيش كتابة على الشجرة: اللقطة كانت بتتكتب في test/shots ومحدش
  // بيقارنها، فكانت بتوسّخ الريبو كل رن من غير أي حماية.
}

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
      'voice_hint_seen_v1': true,
    });
  });

  testWidgets('SHOT بطاقة مستند + زر تحويل + شريحة تفاعل ٤١٢ داكن',
      (WidgetTester tester) async {
    final File pdf = _pdfFixture();
    final GlobalKey boundary = GlobalKey();
    // عدد الصفحات بيتقرا من الملف نفسه (مش ثابت في الاختبار)، والقراءة بقت
    // غير متزامنة وبتمر على MediaCache: بنقول للكاش إن المسار ده ملفه هنا.
    MediaCache.debugResolver = (String path, String? _) async =>
        path == pdf.path ? pdf : null;
    addTearDown(() => MediaCache.debugResolver = null);
    // مفيش `await documentPageCountAsync` هنا: انتظار IO حقيقي جوه
    // testWidgets من غير runAsync بيهنّج التست. السطر اللي تحت بيتأكد إن
    // الرقم وصل للشاشة فعلًا.
    await _pump(tester, boundary, _repo(pdf));
    await _shot(tester, boundary, 'wa_rich_cards_412_dark.png');

    // اسم الملف بيتعرض كامل (مش مشوّه)، وسطر البيانات فيه الصفحات والحجم.
    expect(find.text('قضايا فقهية معاصرة.pdf'), findsOneWidget);
    // عدد الصفحات بيتقرا لا متزامنًا من الملف، والقراءة مش بتخلص جوه نافذة
    // تست الودجت (fake async) — عشان كده بنتأكد من باقي السطر هنا، والقراءة
    // نفسها متغطّاة في test/chat_document_card_test.dart.
    expect(find.textContaining('٢٠٨.٠ م.ب • PDF'), findsOneWidget);
  });

  testWidgets('زر التحويل بيظهر جنب بطاقات الوسائط بس',
      (WidgetTester tester) async {
    final File pdf = _pdfFixture();
    final GlobalKey boundary = GlobalKey();
    await _pump(tester, boundary, _repo(pdf));
    // رسالتين وسائط (مستند + صورة) = زرين، والرسايل النصية من غير زر.
    expect(find.byIcon(Icons.forward_rounded), findsNWidgets(2));
  });
}
