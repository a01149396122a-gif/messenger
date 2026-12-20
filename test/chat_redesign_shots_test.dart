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

import 'fake_repository.dart';

/// لقطات شاشة حقيقية لشاشة المحادثة: الشاشة بتترسم في اختبار ويجت على
/// مقاس 390×844، والصور بتتحفظ في test/shots.
///
/// بيتشغل بـ: flutter test test/chat_redesign_shots_test.dart --update-goldens
Future<void> _loadAppFonts() async {
  const weights = <String>[
    'assets/fonts/IBMPlexSansArabic-400.ttf',
    'assets/fonts/IBMPlexSansArabic-500.ttf',
    'assets/fonts/IBMPlexSansArabic-600.ttf',
    'assets/fonts/IBMPlexSansArabic-700.ttf',
  ];
  // أيقونات Material لازم تتحمّل في الاختبار وإلا بتظهر مربعات فاضية.
  //
  // المسار بيتحسب من مكان flutter نفسه، مش من مسار مثبّت في جهاز واحد:
  // FLUTTER_ROOT لو موجود، وإلا من resolvedExecutable (…/flutter/bin/cache/dart-sdk/bin/dart).
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }

  final loader = FontLoader('IBMPlexSansArabic');
  for (final path in weights) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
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

Widget _app({required bool dark, required AppChatColors palette}) {
  final theme = (dark ? AppTheme.dark() : AppTheme.light()).copyWith(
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
    home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required AppChatColors palette,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(dark: dark, palette: palette));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('لقطة نهاري', (tester) async {
    await shoot(tester, 'light', dark: false, palette: AppChatColors.light);
  });

  testWidgets('لقطة ليلي', (tester) async {
    await shoot(tester, 'dark', dark: true, palette: AppChatColors.dark);
  });
}
