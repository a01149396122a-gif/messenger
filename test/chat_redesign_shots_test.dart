@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'record_channel_mock.dart';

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

const List<String> _chatFontFiles = <String>[
  'assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf',
  'assets/fonts/noto_sans_arabic/NotoSansArabic-Medium.ttf',
  'assets/fonts/noto_sans_arabic/NotoSansArabic-Bold.ttf',
];

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync() &&
    File(_chatFontFiles.first).existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }

  // Cairo: خط الواجهة، بيترسم في الاختبار من أصول المشروع نفسه.
  final cairoLoader = FontLoader('Cairo');
  for (final String weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final File f = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (f.existsSync()) {
      cairoLoader.addFont(
        Future<ByteData>.value(ByteData.view(f.readAsBytesSync().buffer)),
      );
    }
  }
  await cairoLoader.load();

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

  // خط المحادثة المشحون في التطبيق نفسه، بنفس اسم العائلة اللي الشاشة
  // بتستخدمه، فاللقطة بتورّي الخط الحقيقي مش خط بديل.
  final chatFont = FontLoader(AppFonts.chatFamily);
  if (File(_chatFontFiles.first).existsSync()) {
    for (final String path in _chatFontFiles) {
      chatFont.addFont(
        Future<ByteData>.value(
          ByteData.view(File(path).readAsBytesSync().buffer),
        ),
      );
    }
    await chatFont.load();
  }

  // خط التطبيق الحالي (Cairo) من assets، عشان مقارنة الخطوط تبقى حقيقية.
  final cairo = FontLoader(AppFonts.family);
  for (final name in <String>['Regular', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$name.ttf');
    if (!file.existsSync()) continue;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  await cairo.load();

  final noto = FontLoader('Noto Sans Arabic');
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
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة ٧', minutes: 7),
        msg('m6', 6, 'تمام، نتقابل بكره', sender: 'me', minutes: 8),
      ],
    },
  );
  // تاريخ ثابت وقديم أكتر من 6 أيام: ساعتها التسمية بتطلع تاريخ
  // (dd/MM/yyyy) مش وقت نسبي، فاللقطة مستقرة مهما كان تاريخ تشغيل الـCI.
  // قبل كده كانت DateTime.now() فاللقطة بتتغير مع كل دقيقة.
  // اللقطات بتتعرض على صاحب المشروع، فسطر الحالة «متصل الآن» زي المرجع.
  // منطق التاريخ النسبي للبيانات الحقيقية مكانه في الشاشة نفسها.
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

Widget _app({
  required bool dark,
  required AppChatColors palette,
  AppColors? colors,
}) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  // التطبيق نفسه بياخد خط النظام (fontFamily = null). في بيئة الاختبار
  // مفيش خط نظام عربي، فبنرسم بخط عربي محمّل عشان اللقطة تبان زي الجهاز.
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.chatFamily),
    extensions: <ThemeExtension<dynamic>>[
      palette,
      if (colors != null) colors,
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


/// محادثة فيها صورة (بتتحمّل من ملف محلي عن طريق خطّاف الكاش) ورسالة
/// صوتية، لمراجعة الفقاعات الإعلامية.
FakeRepository _mockMediaConversation() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(
    String id,
    int seq,
    String text, {
    String sender = 'friend',
    int minutes = 0,
    String type = 'text',
    Map<String, dynamic>? meta,
    String? replyTo,
  }) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        type: type,
        metadata: meta,
        createdAt: base.add(Duration(minutes: minutes)),
        replyTo: replyTo,
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'شوف الورد ده، جبته من المشتل النهاردة',
            sender: 'me', minutes: 0),
        msg('m2', 2, '',
            type: 'image',
            meta: <String, dynamic>{
              'path': 'chat-1/pink.png',
            },
            minutes: 1),
        msg('m3', 3, 'جميل أوي! ده ورد بلدي؟', minutes: 2, replyTo: 'm1'),
        msg('m4', 4, 'أيوه، وريحته حلوة', sender: 'me', minutes: 3),
        msg('m5', 5, '',
            type: 'voice',
            meta: <String, dynamic>{
              'path': 'chat-1/voice.m4a',
              'duration': 12,
            },
            minutes: 4),
        msg('m6', 6, 'سمعته، صوتك واضح', sender: 'me', minutes: 5),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  repo.readCeiling = 6;
  return repo;
}

/// نسخة العرض الزمردي (ستايل جيمناي): نفس التخطيط والتوكنز بالظبط،
/// الباليتة بس هي اللي بتتغيّر — فقاعة صادرة زمردي غامق بنص فاتح.
AppColors emeraldColors(bool dark) {
  final AppColors base = dark ? AppTheme.emeraldDark : AppTheme.emeraldLight;
  return base.copyWith(
    bubbleOutgoingBg: const Color(0xFF007F5F),
    bubbleOutgoingText: const Color(0xFFFFFFFF),
    bubbleOutgoingMeta: const Color(0xE6FFFFFF),
    bubbleOutgoingLink: const Color(0xFFA7F3D0),
    bubbleIncomingBg: dark ? const Color(0xFF1B2320) : const Color(0xFFFFFFFF),
    bubbleIncomingText: dark ? const Color(0xFFE8EDEA) : const Color(0xFF12201B),
    bubbleIncomingMeta: dark ? const Color(0xFF9BA8A2) : const Color(0xFF4A5A54),
    tickSent: const Color(0xD9FFFFFF),
    tickDelivered: const Color(0xD9FFFFFF),
    tickRead: const Color(0xFF6FD8F5),
  );
}

/// نفس الباليتة الزمردية بس للـAppChatColors (الوقت والتكات).
AppChatColors emeraldPalette(bool dark) =>
    (dark ? AppChatColors.dark : AppChatColors.light).copyWith(
      outgoingBubble: const Color(0xFF007F5F),
      outgoingText: const Color(0xFFFFFFFF),
      outgoingTime: const Color(0xE6FFFFFF),
      statusSent: const Color(0xD9FFFFFF),
      statusDelivered: const Color(0xD9FFFFFF),
      statusRead: const Color(0xFF6FD8F5),
    );

/// نسخة «الفقاعة الفاتحة» من واتساب: صادر #D9FDD3 بنص غامق،
/// والميتا #667781، والتك المقروء #34B7F1. الهيدر والزراير لسه على الزمردي.
AppChatColors get paleOutgoing => AppChatColors.light.copyWith(
      outgoingBubble: const Color(0xFFD9FDD3),
      outgoingText: const Color(0xFF111B21),
      outgoingTime: const Color(0xFF667781),
      statusSent: const Color(0xFF667781),
      statusDelivered: const Color(0xFF667781),
      statusRead: const Color(0xFF34B7F1),
    );

/// مقارنة لون التك المقروء: الأزرق الغامق مقابل الأفتح شوية.
AppChatColors tickBlue(String hex) => AppChatColors.light.copyWith(
      statusRead: Color(int.parse(hex, radix: 16)),
    );

/// حالات ضغط للنص: كلمة واحدة، ونص عربي بينتهي بلينك إنجليزي.
FakeRepository _mockStress(String secondText) {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(String id, int seq, String text, String sender, int minutes) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('s1', 1, 'تمام', 'friend', 0),
        msg('s2', 2, 'أبعتلك اللينك؟', 'me', 1),
        msg('s3', 3, secondText, 'friend', 2),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  repo.readCeiling = 3;
  return repo;
}

/// تلات رسايل مني بحالات مختلفة: اتقرت / وصلت / اتبعتت.
FakeRepository _mockTickStates() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage mine(String id, int seq, String text, int minutes) => ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: 'me',
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        mine('t1', 1, 'دي رسالة اتقرت — علامة زرقا', 0),
        mine('t2', 2, 'ودي وصلت — علامة غامقة', 1),
        mine('t3', 3, 'ودي اتبعتت — علامة فاتحة', 2),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  // readCeiling=1 وdeliveredCeiling=2: الحالات التلاتة مع بعض في لقطة واحدة.
  repo.readCeiling = 1;
  repo.deliveredCeiling = 2;
  return repo;
}

Widget _appFor({
  required bool dark,
  required AppChatColors palette,
  required FakeRepository repo,
  required ChatSummary chat,
}) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  final theme = base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: AppFonts.chatFamily),
    extensions: <ThemeExtension<dynamic>>[palette],
  );
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    theme: theme,
    home: ChatScreen(repository: repo, me: repo.me, chat: chat),
  );
}

void main() {
  // الشاشة بتبني مسجّل الصوت، والبلجن مش موجود في بيئة الاختبار.
  setUp(mockRecordChannel);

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
    AppColors? colors,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_app(dark: dark, palette: palette, colors: colors));
    await tester.pumpAndSettle();
    // نقش الخلفية بيتولد كصورة غير متزامنة (toImage) وبتتخزن لكل لون؛
    // لازم فرصة زمن حقيقية قبل اللقطة وإلا اللقطة تطلع من غير نقش.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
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

  // نسخة العرض الزمردي — مش تعديل على التصميم، نفس الشاشة بباليتة تانية.
  testWidgets('لقطة نهاري زمردي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'emerald_light',
        dark: false,
        palette: emeraldPalette(false),
        colors: emeraldColors(false));
  });

  testWidgets('لقطة ليلي زمردي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'emerald_dark',
        dark: true,
        palette: emeraldPalette(true),
        colors: emeraldColors(true));
  });

  Future<void> shootWith(
    WidgetTester tester,
    String name, {
    required bool dark,
    required AppChatColors palette,
    required FakeRepository repo,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    // فك ترميز الصور في اختبارات الودجت بيتعمل على الـevent loop الحقيقي،
    // فبنبني الشاشة كلها جوه runAsync بدل ما الصورة تطلع مربع أبيض.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        _appFor(dark: dark, palette: palette, repo: repo, chat: _chatWithPhoto()),
      );
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
      await tester.pump();
    });
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      // فقاعة الصوت عندها أنيميشن ما بيخلصش (مفيش ملف صوت في بيئة الاختبار)،
      // فـpumpAndSettle بيعلّق للأبد. بنصوّر على فريم ثابت بدل ما نستنى.
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  testWidgets('لقطة صورة وصوت', skip: !_fontsReady, (tester) async {
    MediaCache.debugResolver = (String path, String? bucket) async {
      // الصورة لها ملف صورة، أما الصوت فيرجع null بدل تمرير PNG لمستخرج الموجة.
      if (path != 'chat-1/pink.png') return null;
      final image = File('test/fixtures/pink.png');
      return image.existsSync() ? image : null;
    };
    addTearDown(() => MediaCache.debugResolver = null);
    await shootWith(tester, 'media_light',
        dark: false,
        palette: AppChatColors.light,
        repo: _mockMediaConversation(),
        settle: false);
  });

  testWidgets('حالات علامة القراءة — نهاري', skip: !_fontsReady, (tester) async {
    await shootWith(tester, 'ticks_light',
        dark: false, palette: AppChatColors.light, repo: _mockTickStates());
  });

  testWidgets('حالات علامة القراءة — ليلي', skip: !_fontsReady, (tester) async {
    await shootWith(tester, 'ticks_dark',
        dark: true, palette: AppChatColors.dark, repo: _mockTickStates());
  });

  testWidgets('لقطة نهاري بخط Cairo', skip: !_fontsReady, (tester) async {
    AppFonts.chatFontOverride = AppFonts.family;
    addTearDown(() => AppFonts.chatFontOverride = null);
    await shoot(tester, 'light_cairo', dark: false, palette: AppChatColors.light);
  });

  testWidgets('لقطة الفقاعة الفاتحة (اختيار)', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'pale_light', dark: false, palette: paleOutgoing);
  });

  testWidgets('ضغط: كلمة واحدة', skip: !_fontsReady, (tester) async {
    await shootWith(tester, 'stress_one_word',
        dark: false,
        palette: AppChatColors.light,
        repo: _mockStress('تمام'));
  });

  testWidgets('ضغط: كلمة واحدة «تم»', skip: !_fontsReady, (tester) async {
    await shootWith(tester, 'stress_tam',
        dark: false,
        palette: AppChatColors.light,
        repo: _mockStress('تم'));
  });

  testWidgets('ضغط: آخر سطر مليان فالميتا تنزل سطر', skip: !_fontsReady,
      (tester) async {
    // سطر طويل آخر كلمة فيه واصلة لآخر العرض، فمفيش مكان للوقت جنبه.
    await shootWith(tester, 'stress_meta_wrap',
        dark: false,
        palette: AppChatColors.light,
        repo: _mockStress(
            'الكلام ده طويل خالص ومحتاج ياخد سطرين كاملين عشان نشوف الوقت بينزل تحت آخر كلمة لوحده'));
  });

  testWidgets('ضغط: نص بينتهي بلينك إنجليزي', skip: !_fontsReady, (tester) async {
    await shootWith(tester, 'stress_url',
        dark: false,
        palette: AppChatColors.light,
        repo: _mockStress('شوف التفاصيل هنا https://example.com/very/long/path?x=1'));
  });

  testWidgets('لون التك — 53BDEB', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'tick_53', dark: false, palette: tickBlue('FF53BDEB'));
  });

  testWidgets('لون التك — 6FD8F5', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'tick_6f', dark: false, palette: tickBlue('FF6FD8F5'));
  });

  testWidgets('هيدر — متصل الآن', skip: !_fontsReady, (tester) async {
    final repo = _mockConversation();
    repo.lastSeen['friend'] = DateTime.now();
    await shootWith(tester, 'header_online',
        dark: false, palette: AppChatColors.light, repo: repo);
  });

  testWidgets('مقارنة الخطوط: Cairo مقابل Noto Naskh', skip: !_fontsReady,
      (tester) async {
    tester.view.physicalSize = const Size(390, 380);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const String sample = 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح';
    Widget panel(String family, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.u8),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, fontFamily: AppFonts.chatFamily, color: Color(0xFF666666)),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: Space.u12, vertical: Space.u10),
                decoration: BoxDecoration(
                  color: const Color(0xFFD9FDD3),
                  borderRadius: BorderRadius.circular(Radii.r18),
                ),
                child: Text(
                  sample,
                  style: TextStyle(
                    fontFamily: family,
                    fontSize: 16,
                    height: 1.5,
                    color: const Color(0xFF111B21),
                  ),
                ),
              ),
            ],
          ),
        );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          backgroundColor: const Color(0xFFF2F2F2),
          body: Padding(
            padding: const EdgeInsets.all(Space.u12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                panel(AppFonts.family, 'Cairo (الخط الحالي)'),
                const SizedBox(width: Space.u12),
                panel(AppFonts.chatFamily, 'Noto Naskh Arabic'),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/font_compare.png'),
    );
  });
}
