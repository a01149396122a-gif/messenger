import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/design/widgets/app_header.dart';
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

FakeRepository _repo() {
  final DateTime yesterday = DateTime(2026, 12, 22, 10, 20);
  final DateTime today = DateTime(2026, 12, 23, 9, 12);
  ChatMessage msg(
    String id,
    int seq,
    String text,
    DateTime at, {
    String sender = 'friend',
    String? replyTo,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: at,
        replyTo: replyTo,
      );

  final repo = FakeRepository(
    me: _me,
    chats: <ChatSummary>[_chat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟', yesterday),
        msg(
          'm2',
          2,
          'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
          yesterday.add(const Duration(minutes: 2)),
          sender: 'me',
        ),
        msg('m3', 3, 'صباح الخير', today, sender: 'me'),
        // نص قصير + اقتباس أعرض منه: الميتا لازم تتثبّت في الزاوية
        // السفلية للفقاعة النهائية، مش تعوم في النص.
        msg(
          'm4',
          4,
          'تمام',
          today.add(const Duration(minutes: 8)),
          replyTo: 'm2',
        ),
        msg('m5', 5, 'هتيجي القعدة النهاردة؟', today.add(const Duration(minutes: 9))),
        msg('m6', 6, 'الساعة ٧ في القهوة', today.add(const Duration(minutes: 9))),
      ],
    },
  );
  repo.readCeiling = 6;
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

/// نفس ثيم التطبيق بالظبط: الباليت الحالية (waDark) بتمر من الجسر
/// `toChatColors()`، فاللقطة بتعكس اللي المستخدم بيشوفه مش باليت موازية.
ThemeData _theme() => AppTheme.dark();

Widget _app({required double textScale}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontFamily: 'Cairo'),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
      home: ChatScreen(
        repository: _repo(),
        me: _me,
        chat: _chat(),
      ),
    );

void main() {
  setUp(mockRecordChannel);
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);
  setUp(() {
    // الباليت الافتراضية بقت luxury (palette_store.dart:19) — والتست ده بيقيس
    // علاقة واتساب (هيدر = لون ورق الشات) على waDark. بنثبّت الباليتة صراحةً
    // بدل ما نعتمد على الافتراضي، فالعلاقة تفضل متحققة مهما اتغيّر الافتراضي.
    PaletteStore.current.value = AppPalette.waDark;
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  tearDown(() {
    // ما نسرّبش الباليتة لباقي الملفات في نفس الـisolate.
    PaletteStore.current.value = AppPalette.luxury;
  });

  testWidgets('هيدر الشات بلون البار المقاس من واتساب (#1F2C34)',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(textScale: 1.0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // **الرقم الصح مقاس من جهاز عبدالله، مش مخترع.**
    //
    // التست ده كان بيحرس «الهيدر = لون ورق الشات» (#0B141A) — ده كان صح على
    // لقطة **قديمة**، والباليتة اتغيّرت ٢٧/١٢ لأرقام مقاسة من لقطات واتساب
    // الحقيقي على جهازه: الهيدر #1F2C34 والورق #0B1014، وهما فعلًا مختلفين
    // في واتساب ٢٠٢٦. الكود (`chat_screen.dart` → `c.topBarBg`) بيطابق
    // واتساب؛ التست كان بيحرس رقم إحنا اللي كتبناه، فبقى يحرس الغلط.
    final chat = AppPalette.waDark.toChatColors();
    final AppHeader header =
        tester.widget<AppHeader>(find.byType(AppHeader).first);
    expect(header.color, const Color(0xFF1F2C34));
    expect(header.color, chat.topBarBg);
  });
}
