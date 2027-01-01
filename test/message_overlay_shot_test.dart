import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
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

    // الضغط المطول الحقيقي هو اللي بيفتح القائمة دلوقتي (showMenu جوّه
    // ChatScreen). الـoverlay اللي كان بيتنادى مباشرة اتشال من lib،
    // فاللقطة بتتصوّر من نفس المسار اللي المستخدم بيمشيه.
    await tester.longPress(target);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    // لازم القائمة تكون مفتوحة فعلًا: شريط الأزرار نفسه في الشجرة.
    expect(find.byType(MessageActionsOverlay), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/message_overlay_after.png'),
    );
  });
}
