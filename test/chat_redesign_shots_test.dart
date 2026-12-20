import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

/// لقطات شاشة حقيقية لشاشة المحادثة: الشاشة بتترسم في اختبار ويجت على
/// مقاس 390×844، والصور بتتحفظ في test/shots.
///
/// بيتشغل بـ: flutter test test/chat_redesign_shots_test.dart --update-goldens
/// خطوط اللقطة: النظام ماعندهوش خط عربي في بيئة الاختبار، فبنحمّل Roboto
/// (من كاش Flutter) وخط عربي لو موجود محليًا. لو مش موجودين الاختبار
/// بيتخطّى بدل ما يرسم مربعات.
/// مسار كاش Flutter بيتحسب من مكان flutter نفسه، مش مسار مثبّت في جهاز
/// واحد: FLUTTER_ROOT لو موجود، وإلا من resolvedExecutable.
String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }

  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  // الخط العربي بيتضاف كمان لعائلة Roboto: أي ستايل جاي من برّه الـ
  // TextTheme (زي عنوان الـ AppBar) بيستخدم Roboto، ولأنه مفيهوش عربي
  // كان بيطلع مربعات فاضية في اللقطات.
  final arabicForRoboto = File('/tmp/fonts/NotoSansArabic.ttf');
  if (arabicForRoboto.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(
        ByteData.view(arabicForRoboto.readAsBytesSync().buffer),
      ),
    );
  }
  await roboto.load();

  // خط الاختبار الافتراضي بيرسم مربعات فاضية لأي نص من غير عائلة خط.
  // تحميل الخط العربي تحته بيخلّي كل النصوص تترسم صح في اللقطات.
  final notoFile = File('/tmp/fonts/NotoSansArabic.ttf');
  final defaultFont = FontLoader('FlutterTest');
  if (notoFile.existsSync()) {
    defaultFont.addFont(
      Future<ByteData>.value(ByteData.view(notoFile.readAsBytesSync().buffer)),
    );
  }
  await defaultFont.load();

  final noto = FontLoader('Noto Sans Arabic');
  final robotoRegular = File('$_sdkFonts/Roboto-Regular.ttf');
  if (robotoRegular.existsSync()) {
    noto.addFont(
      Future<ByteData>.value(
        ByteData.view(robotoRegular.readAsBytesSync().buffer),
      ),
    );
  }
  if (notoFile.existsSync()) {
    noto.addFont(
      Future<ByteData>.value(ByteData.view(notoFile.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

/// نفس محادثة الموك-أب: ست رسايل، واحدة منها رد مقتبس.
FakeRepository _mockConversation() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(
    String id,
    int seq,
    String text, {
    String sender = 'friend',
    int minutes = 0,
    String? replyTo,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
        replyTo: replyTo,
      );

  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4, replyTo: 'm2'),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟', sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة 7', minutes: 7),
        msg('m6', 6, 'تمام، نتقابل بكره', sender: 'me', minutes: 8),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime.now();
  repo.readCeiling = 6;
  return repo;
}

/// نفس المحادثة بس بصورة حقيقية للطرف التاني (زي ما المستخدم طلب:
/// اللقطات لازم تطلع فيها صور فعلية، مش دوائر حروف).
ChatSummary _chatWithPhoto() {
  final base = directChat();
  return ChatSummary(
    id: base.id,
    type: base.type,
    title: base.title,
    myRole: base.myRole,
    seq: base.seq,
    members: <ChatMemberInfo>[
      base.members.first,
      const ChatMemberInfo(
        userId: 'friend',
        role: ChatRole.member,
        username: 'sara',
        displayName: 'سارة',
        avatarUrl: avatarWoman1,
      ),
    ],
    lastMessageText: base.lastMessageText,
    lastMessageAt: base.lastMessageAt,
  );
}

Widget _app({required bool dark, required AppChatColors palette}) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  // التطبيق نفسه بياخد خط النظام (fontFamily = null). في بيئة الاختبار
  // مفيش خط نظام عربي، فبنرسم بخط عربي محمّل عشان اللقطة تبان زي الجهاز.
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
    extensions: <ThemeExtension<dynamic>>[
      dark ? AppTokens.dark : AppTokens.light,
      palette,
    ],
  );
  final repo = _mockConversation();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    // التطبيق الحقيقي بيحط الاتجاه على الشجرة كلها؛ من غيره الاختبار
    // بيرسم الشاشة LTR فتطلع معكوسة.
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: theme,
    home: ChatScreen(repository: repo, me: repo.me, chat: _chatWithPhoto()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required AppChatColors palette,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_app(dark: dark, palette: palette));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('لقطة نهاري', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'light', dark: false, palette: AppChatColors.light);
  });

  testWidgets('لقطة ليلي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'dark', dark: true, palette: AppChatColors.dark);
  });
}
