@Tags(['golden'])
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'record_channel_mock.dart';

/// لقطات مطابقة واتساب: نفس شاشة المحادثة الحقيقية، بعرض ٤١٢ و٣٢٠،
/// RTL، الوضع الليلي، ومقياس نص ١.٠ و١.٣.
///
/// بيتشغل بـ:
///   flutter test test/wa_parity_shots_test.dart --update-goldens
///
/// الرسائل مختارة عشان تغطي الحالات الأربع المطلوبة في المراجعة:
/// رسالة عادية، فقاعة رد باقتباس أعرض من نصها (حالة الميتا العائمة)،
/// مجموعة من تلات رسايل متتالية (الذيل على الأولى بس)، وفاصل التاريخ.

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat() => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: const <ChatMemberInfo>[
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
      lastMessageText: 'الساعة ٧ في القهوة',
      lastMessageAt: DateTime(2026, 12, 23, 9, 21),
    );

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

  // خط التطبيق الحقيقي، مش بديل: المطابقة بتتقاس على Cairo.
  await load('Cairo', <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]);
  // أي نص بيطلب Roboto في الشجرة (Material) بياخد نفس الخط العربي.
  await load('Roboto', <String>['assets/fonts/cairo/Cairo-Regular.ttf']);
  // خط المحادثة الحقيقي في التطبيق: من غيره القياس بيرجع لمقاييس خط
  // بديل والوقت بيطلع مركّب على آخر كلمة (عيب في بيئة الاختبار مش في
  // الشاشة).
  await load('NotoSansArabic', <String>[
    'assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf',
  ]);
}

FakeRepository _repo(String state) {
  final DateTime yesterday = DateTime(2026, 12, 22, 10, 20);
  final DateTime today = DateTime(2026, 12, 23, 9, 12);
  ChatMessage msg(String id, int seq, String text, DateTime at,
          {String sender = 'friend', String? replyTo}) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: at,
        replyTo: replyTo,
      );

  final List<ChatMessage> messages = <ChatMessage>[
    msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟', yesterday),
    msg(
      'm2',
      2,
      'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
      yesterday.add(const Duration(minutes: 2)),
      sender: 'me',
    ),
    msg('m3', 3, 'صباح الخير', today, sender: 'me'),
    msg('m4', 4, 'تمام', today.add(const Duration(minutes: 8)), replyTo: 'm2'),
    msg('m5', 5, 'هتيجي القعدة النهاردة؟', today.add(const Duration(minutes: 9))),
    msg('m6', 6, 'الساعة ٧ في القهوة', today.add(const Duration(minutes: 9))),
  ];

  if (state == 'chips') {
    messages
      ..clear()
      ..addAll(<ChatMessage>[
        ChatMessage(
          id: 'voice-1',
          chatId: 'chat-1',
          seq: 1,
          senderId: 'friend',
          content: '',
          type: 'voice',
          createdAt: yesterday,
          metadata: <String, dynamic>{
            'path': 'chat-1/friend/voice.m4a',
            'duration': 8,
            'waveform': <int>[for (int i = 0; i < 48; i++) 20 + ((i * 17) % 70)],
          },
        ),
        ChatMessage(
          id: 'system-1',
          chatId: 'chat-1',
          seq: 2,
          senderId: 'friend',
          content: 'تم تشغيل الرسائل المختفية',
          type: 'system',
          createdAt: today,
        ),
      ]);
  }

  if (state == 'long') {
    messages
      ..clear()
      ..addAll(<ChatMessage>[
        msg(
          'l1',
          1,
          'الملف اللي بعتّه امبارح فيه مراجعة طويلة محتاجة نقعد عليها كلنا، '
              'ومحتاجين نحدد مين المسؤول عن كل بند قبل الاجتماع اللي يوم الخميس '
              'الصبح بدري عشان نلحق نبعت الملاحظات للعميل في نفس اليوم.',
          today,
        ),
        msg(
          'l2',
          2,
          'تمام',
          today.add(const Duration(minutes: 3)),
          sender: 'me',
          replyTo: 'l1',
        ),
      ]);
  }

  final FakeRepository repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{
      if (state != 'empty' && state != 'error') 'chat-1': messages,
    },
  );
  repo.readCeiling = 6;
  if (state == 'error') {
    // خطأ سيرفر (مش انقطاع نت): ده اللي بيعرض شريط الخطأ الأحمر.
    repo.watchMessagesError = Exception('تعذّر تحميل الرسايل');
  }
  if (state == 'offline') {
    // انقطاع نت: الشاشة بتعرض شريط «مفيش نت» مش شريط الخطأ.
    repo.watchMessagesError = const SocketException('no network');
  }
  return repo;
}

Widget _app({
  required double textScale,
  required String state,
  Brightness brightness = Brightness.dark,
}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: brightness == Brightness.dark ? AppTheme.dark() : AppTheme.light(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: ChatScreen(
        repository: _repo(state),
        me: _me,
        chat: _chat(),
      ),
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
    MediaCache.debugResolver = (String path, String? bucketId) async => null;
  });
  tearDown(() => MediaCache.debugResolver = null);

  Future<void> shot(
    WidgetTester tester, {
    required double width,
    required double scale,
    required String state,
    required String name,
    double height = 900,
    Brightness brightness = Brightness.dark,
    bool settle = true,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(textScale: scale, state: state, brightness: brightness),
    );
    await tester.pump();
    if (settle) {
      // «مفيش رسايل لسه» بتظهر بعد ٩٠٠ مللي (شوف ChatScreen)، والهيكل
      // بيفضل بيرسم طول ما الشاشة فاضية — فبنقدّم الساعة بخطوات ثابتة.
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    } else {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('chat visual fixes 360', (WidgetTester tester) async {
    await shot(
      tester,
      width: 360,
      height: 800,
      scale: 1.0,
      state: 'chips',
      name: 'chat_visual_fixes_360',
    );
    expect(find.byIcon(Icons.mic_rounded), findsOneWidget);
    expect(find.byIcon(Icons.send_rounded), findsNothing);
  });

  testWidgets('chat state empty', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'empty', name: 'state_empty_412');
  });

  testWidgets('chat state loading', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'default', name: 'state_loading_412', settle: false);
  });

  testWidgets('chat state error', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'error', name: 'state_error_412');
  });

  testWidgets('chat state long 412', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'long', name: 'state_long_412');
  });

  testWidgets('chat state long 320 at 1.3', (WidgetTester tester) async {
    await shot(tester, width: 320, scale: 1.3, state: 'long', name: 'state_long_320_13');
  });

  testWidgets('حالة الفشل: جسم خطأ بزر «جرّب تاني» مش رسالة الفراغ',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(textScale: 1.0, state: 'error'));
    await tester.pump();
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // رسالة الفراغ بتقول للمستخدم إن المحادثة جديدة وهو مش عارف يحمّل.
    expect(find.textContaining('مفيش رسايل'), findsNothing);
    expect(find.text('جرّب تاني'), findsOneWidget);
  });

  testWidgets('chat state offline', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'offline', name: 'state_offline_412');
  });

  testWidgets('chat state light', (WidgetTester tester) async {
    await shot(tester, width: 412, scale: 1.0, state: 'default', name: 'state_light_412', brightness: Brightness.light);
  });

  // حارس شريط الكتابة: (١) عرض الحقل بيكبر مع الشاشة، مش بيصغر — كان على
  // ٤١٢ أضيق منه على ٣٦٠ لأن التفريع «ضيق/واسع» عند ٣٦٠ كان بيدّي ٣٦٠
  // قواعد الواسع. (٢) مساحة لمس كل زرار ≥٤٤ حتى لو الأيقونة نفسها ٢٠.
  final Map<double, double> fieldWidths = <double, double>{};
  for (final double w in <double>[320, 360, 412]) {
    testWidgets('عرض حقل الكتابة على ${w.toInt()}', (WidgetTester tester) async {
      tester.view.physicalSize = Size(w, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(textScale: 1.3, state: 'long'));
      await tester.pump();
      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final double width = tester.getSize(find.byType(TextField).first).width;
      fieldWidths[w] = width;
      expect(width, greaterThanOrEqualTo(84),
          reason: 'حقل الكتابة على ${w.toInt()}dp بقى $width — «مراسلة» بتتقص');
      for (final String tip in <String>['ملصقات وإيموجي', 'مرفقات', 'كاميرا']) {
        final Size size = tester.getSize(find.byTooltip(tip));
        expect(size.width, greaterThanOrEqualTo(44),
            reason: 'مساحة لمس «$tip» بقت ${size.width}dp — أقل من ٤٤');
        expect(size.height, greaterThanOrEqualTo(44),
            reason: 'مساحة لمس «$tip» بقت ${size.height}dp — أقل من ٤٤');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('عرض الحقل بيكبر مع عرض الشاشة', (WidgetTester tester) async {
    expect(fieldWidths.length, 3, reason: 'التستات اللي فوق لازم تكون اجرت');
    expect(fieldWidths[360]!, greaterThan(fieldWidths[320]!),
        reason: '٣٦٠ أضيق من ٣٢٠: ${fieldWidths[320]} → ${fieldWidths[360]}');
    expect(fieldWidths[412]!, greaterThan(fieldWidths[360]!),
        reason: '٤١٢ أضيق من ٣٦٠: ${fieldWidths[360]} → ${fieldWidths[412]}');
  });
}
