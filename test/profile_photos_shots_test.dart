import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_repository.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// لقطات صور البروفايل: قايمة المحادثات، هيدر المحادثة، شاشة المكالمة،
/// وشاشة البروفايل — نهاري وليلي، بصور أشخاص حقيقية.
///
/// بيتشغل بـ:
///   flutter test test/profile_photos_shots_test.dart --update-goldens

/// حالات جاهزة للشريط: حالتي، وسارة، ومنى — عشان اللقطة تبيّن الشريط
/// زي ما المستخدم بيشوفه، مش شاشة خطأ.
FakeStatusRepository _statusRepo() {
  final now = DateTime.now();
  StatusItem item(String id, String uid, String text, int minutes) =>
      StatusItem(
        id: id,
        userId: uid,
        kind: 'text',
        text: text,
        backgroundColor: 0xFF1F7A5A,
        createdAt: now.subtract(Duration(minutes: minutes)),
        expiresAt: now.add(const Duration(hours: 20)),
      );
  return FakeStatusRepository(
    feed: StatusFeed(
      items: <StatusItem>[
        item('s1', 'me', 'يوم طويل', 30),
        item('s2', 'friend', 'قهوة الصبح', 60),
        item('s3', 'friend', 'الشغل خلص', 20),
        item('s4', 'mona', 'بحر', 90),
      ],
      authors: const <String, StatusAuthor>{
        'me': StatusAuthor(
            id: 'me', displayName: 'عبدالله', avatarUrl: avatarMan1),
        'friend': StatusAuthor(
            id: 'friend', displayName: 'سارة', avatarUrl: avatarWoman1),
        'mona': StatusAuthor(
            id: 'mona', displayName: 'منى', avatarUrl: avatarWoman3),
      },
      mySeenIds: const <String>{'s4'},
    ),
  );
}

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
    iconLoader.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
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
  if (notoFile.existsSync()) {
    noto.addFont(
      Future<ByteData>.value(ByteData.view(notoFile.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

ThemeData _theme(bool dark) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  // عنوان الـ AppBar بييجي من appBarTheme مش من textTheme، وفي بيئة
  // الاختبار الخط الافتراضي بيرسم مربعات فاضية — فبنحدد الخط هنا كمان.
  final titleStyle =
      base.appBarTheme.titleTextStyle ?? base.textTheme.titleLarge;
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: titleStyle?.copyWith(fontFamily: 'Noto Sans Arabic'),
    ),
    extensions: <ThemeExtension<dynamic>>[
      dark ? AppTokens.dark : AppTokens.light,
      dark ? AppChatColors.dark : AppChatColors.light,
    ],
  );
}

Widget _wrap({required bool dark, required Widget home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(dark),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

FakeRepository _chatListRepo() {
  final now = DateTime(2026, 12, 20, 21, 40);
  ChatSummary direct({
    required String id,
    required String uid,
    required String name,
    String? avatar,
    required String preview,
    required int minutes,
    int unread = 0,
  }) =>
      ChatSummary(
        id: id,
        type: ChatType.direct,
        title: '',
        myRole: ChatRole.owner,
        seq: 10,
        members: <ChatMemberInfo>[
          const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله',
            avatarUrl: avatarMan1,
          ),
          ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name,
            avatarUrl: avatar,
          ),
        ],
        lastMessageText: preview,
        lastMessageAt: now.subtract(Duration(minutes: minutes)),
        lastSenderId: uid,
        unreadCount: unread,
      );

  final chats = <ChatSummary>[
    direct(
      id: 'c1',
      uid: 'sara',
      name: 'سارة',
      avatar: avatarWoman1,
      preview: 'تمام، نتقابل الساعة ٧',
      minutes: 2,
      unread: 2,
    ),
    ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.owner,
      seq: 22,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'omar',
          role: ChatRole.member,
          username: 'omar',
          displayName: 'عمر',
          avatarUrl: avatarMan3,
        ),
        ChatMemberInfo(
          userId: 'nour',
          role: ChatRole.member,
          username: 'nour',
          displayName: 'نور',
          avatarUrl: avatarWoman3,
        ),
      ],
      photoUrl: 'chat/g1/uid/group.png',
      lastMessageText: 'عمر: أنا جاي بعد شوية',
      lastMessageAt: now.subtract(const Duration(minutes: 9)),
      lastSenderId: 'omar',
    ),
    direct(
      id: 'c2',
      uid: 'mona',
      name: 'منى',
      avatar: avatarWoman2,
      preview: 'ابعتلي الملف لما تخلص',
      minutes: 40,
    ),
    ChatSummary(
      id: 'g2',
      type: ChatType.group,
      title: 'شغل',
      myRole: ChatRole.member,
      seq: 5,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.member,
          username: 'abdullah',
          displayName: 'عبدالله',
          avatarUrl: avatarMan1,
        ),
        ChatMemberInfo(
          userId: 'khaled',
          role: ChatRole.owner,
          username: 'khaled',
          displayName: 'خالد',
        ),
      ],
      lastMessageText: 'خالد: الاجتماع بكره الصبح',
      lastMessageAt: now.subtract(const Duration(hours: 3)),
      lastSenderId: 'khaled',
    ),
    direct(
      id: 'c3',
      uid: 'khaled',
      name: 'خالد',
      preview: 'أبشر',
      minutes: 120,
    ),
  ];
  return FakeRepository(chats: chats, me: _me);
}

ChatSummary _directChat() => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 6,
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
      lastMessageText: 'تمام، نتقابل بكره',
      lastMessageAt: DateTime(2026, 12, 20, 10, 32),
    );

FakeRepository _chatRepo() {
  final base = DateTime(2026, 12, 20, 10, 24);
  ChatMessage msg(String id, int seq, String text,
          {String sender = 'friend', int minutes = 0}) =>
      ChatMessage(
        id: id,
        chatId: 'chat-1',
        seq: seq,
        senderId: sender,
        content: text,
        createdAt: base.add(Duration(minutes: minutes)),
      );
  final repo = FakeRepository(
    chats: <ChatSummary>[_directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟',
            sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة 7', minutes: 7),
      ],
    },
    me: _me,
  );
  repo.lastSeen['friend'] = DateTime.now();
  repo.readCeiling = 6;
  return repo;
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
    required Widget Function() build,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_wrap(dark: dark, home: build()));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  for (final dark in <bool>[false, true]) {
    final suffix = dark ? 'dark' : 'light';

    testWidgets('قايمة المحادثات $suffix', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        'chats_$suffix',
        dark: dark,
        build: () => ChatListScreen(
          repository: _chatListRepo(),
          auth: AuthService(),
          me: _me,
          statusRepository: _statusRepo(),
        ),
      );
    });

    testWidgets('هيدر المحادثة $suffix', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        'header_$suffix',
        dark: dark,
        build: () {
          final repo = _chatRepo();
          return ChatScreen(
            repository: repo,
            me: _me,
            chat: _directChat(),
          );
        },
      );
    });

    testWidgets('شاشة المكالمة $suffix', skip: !_fontsReady, (tester) async {
      await shoot(
        tester,
        'call_$suffix',
        dark: dark,
        build: () => CallView(
          state: const CallUiState(
            phase: CallPhase.active,
            peerId: 'friend',
            peerName: 'سارة',
            peerAvatar: avatarWoman1,
            duration: Duration(minutes: 1, seconds: 5),
          ),
          onAccept: () {},
          onDecline: () {},
          onHangUp: () {},
          onMute: () {},
          onSpeaker: () {},
        ),
      );
    });
  }
}
