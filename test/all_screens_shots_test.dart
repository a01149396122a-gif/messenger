@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/features/profile/blocked_users_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';
import 'fake_status_repository.dart';
import 'record_channel_mock.dart';

/// لقطات كل الشاشات الموجودة في البناء الحالي، نهاري وليلي، بصور حقيقية.
/// بيتشغل بـ:
///   flutter test test/all_screens_shots_test.dart --update-goldens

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

/// خط واحد فيه العربي والاتيني مع بعض (Almarai). خطين مختلفين في نفس
/// العائلة بيخلي المحرّك يرسم مربعات لأحد النصين.
File get _uiFont => File('/tmp/fonts/Almarai-Regular.ttf');
File get _uiFontBold => File('/tmp/fonts/Almarai-Bold.ttf');

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    _uiFont.existsSync() &&
    _uiFontBold.existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }

  Future<void> loadFamily(String family) async {
    // الخطوط اللي كانت في /tmp/fonts أو assets اتشالت، فلو مش موجودة
    // بنكمّل بخط الاختبار الافتراضي بدل ما الاختبار يقع.
    if (!_uiFont.existsSync()) return;
    final loader = FontLoader(family);
    loader.addFont(
      Future<ByteData>.value(ByteData.view(_uiFont.readAsBytesSync().buffer)),
    );
    if (_uiFontBold.existsSync()) {
      loader.addFont(
        Future<ByteData>.value(
          ByteData.view(_uiFontBold.readAsBytesSync().buffer),
        ),
      );
    }
    await loader.load();
  }

  for (final family in <String>[
    'Roboto',
    'Noto Sans Arabic',
    'FlutterTest',
    'Almarai',
  ]) {
    await loadFamily(family);
  }
}

ThemeData _theme(bool dark) {
  final base = dark ? AppTheme.dark() : AppTheme.light();
  final titleStyle = base.appBarTheme.titleTextStyle ?? base.textTheme.titleLarge;
  const buttonText = TextStyle(
    fontFamily: 'Roboto',
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(fontFamily: 'Roboto'),
    // ListTile بيحط DefaultTextStyle من listTileTheme من غير عائلة خط،
    // فكانت عناوين الصفوف بتطلع مربعات في اللقطات.
    listTileTheme: base.listTileTheme.copyWith(
      titleTextStyle: (base.listTileTheme.titleTextStyle ??
              base.textTheme.titleMedium)
          ?.copyWith(fontFamily: 'Roboto'),
      subtitleTextStyle: (base.listTileTheme.subtitleTextStyle ??
              base.textTheme.bodyMedium)
          ?.copyWith(fontFamily: 'Roboto'),
    ),
    // أزرار Material بتاخد ستايل نص من غير عائلة خط كمان
    filledButtonTheme: FilledButtonThemeData(
      style: (base.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
        textStyle: const WidgetStatePropertyAll<TextStyle>(buttonText),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: (base.outlinedButtonTheme.style ?? const ButtonStyle()).copyWith(
        textStyle: const WidgetStatePropertyAll<TextStyle>(buttonText),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: (base.textButtonTheme.style ?? const ButtonStyle()).copyWith(
        textStyle: const WidgetStatePropertyAll<TextStyle>(buttonText),
      ),
    ),
    appBarTheme: base.appBarTheme.copyWith(
      titleTextStyle: titleStyle?.copyWith(fontFamily: 'Roboto'),
    ),
    extensions: <ThemeExtension<dynamic>>[
      dark ? AppChatColors.dark : AppChatColors.light,
    ],
  );
}

Widget _wrap({required bool dark, required Widget home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(dark),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Roboto'),
          child: child ?? const SizedBox.shrink(),
        ),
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

FakeRepository _chatsRepo() {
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

  return FakeRepository(
    me: _me,
    chats: <ChatSummary>[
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
    ],
  );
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
    me: _me,
    chats: <ChatSummary>[_directChat()],
    messages: <String, List<ChatMessage>>{
      'chat-1': <ChatMessage>[
        msg('m1', 1, 'إزيك يا عبدالله، أخبار الشغل إيه؟'),
        msg('m2', 2, 'الحمد لله، خلصت الحاجة اللي كنت شغال عليها امبارح',
            sender: 'me', minutes: 2),
        msg('m3', 3, 'جامد والله، ألف مبروك', minutes: 4),
        msg('m4', 4, 'ربنا يكرمك. هتيجي القعدة بكره؟', sender: 'me', minutes: 6),
        msg('m5', 5, 'أكيد، نتقابل بكره الساعة ٧', minutes: 7),
      ],
    },
  );
  repo.lastSeen['friend'] = DateTime.now();
  repo.readCeiling = 6;
  return repo;
}

void main() {
  // الشاشة بتبني مسجّل الصوت، والبلجن مش موجود في بيئة الاختبار.
  setUp(mockRecordChannel);

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      // طلب إعفاء البطارية بيظهر مرة واحدة أول فتح وبيفتح حوار فوق الشاشة
      // في اللقطات؛ بنعلّمه كإنه اتعرض.
      'battery_exemption_prompt_v1': true,
    });
    resetAvatars();
    useLocalAvatarFiles();
  });
  tearDown(resetAvatars);

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required bool dark,
    required Widget Function() build,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_wrap(dark: dark, home: build()));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  final animated = <String>{};

  /// حالات حقيقية للشريط: ٣ أشخاص، واحدة فيهم مشاهدة — عشان اللقطة تبان
  /// بالشريط بدل باندل خطأ.
  StatusFeed statusFeed() {
    final DateTime now = DateTime.now();
    StatusItem item(String id, String user, String text, int minutes) =>
        StatusItem(
          id: id,
          userId: user,
          kind: 'text',
          text: text,
          backgroundColor: 0xFF007F5F,
          createdAt: now.subtract(Duration(minutes: minutes)),
          expiresAt: now.add(const Duration(hours: 20)),
        );
    return StatusFeed(
      items: <StatusItem>[
        item('st1', 'sara', 'صباح الخير', 30),
        item('st2', 'friend', 'شغل النهاردة', 120),
        item('st3', 'khaled', 'قهوة؟', 200),
        item('st4', 'shoug', 'وصلت', 400),
      ],
      authors: const <String, StatusAuthor>{
        'sara': StatusAuthor(id: 'sara', displayName: 'سارة'),
        'friend': StatusAuthor(id: 'friend', displayName: 'عمرو'),
        'khaled': StatusAuthor(id: 'khaled', displayName: 'خالد'),
        'shoug': StatusAuthor(id: 'shoug', displayName: 'شوق'),
      },
      // شوق مشاهدة، والباقي لأ.
      mySeenIds: <String>{'st4'},
    );
  }

  final screens = <String, Widget Function()>{
    's_chats': () => ChatListScreen(
          repository: _chatsRepo(),
          auth: AuthService(),
          me: _me,
          statusRepository: FakeStatusRepository(feed: statusFeed()),
        ),
    's_settings': () => SettingsScreen(
          repository: _chatsRepo(),
          auth: AuthService(),
          me: _me,
        ),
    's_chat': () => ChatScreen(
          repository: _chatRepo(),
          me: _me,
          chat: _directChat(),
        ),
    's_profile': () => ProfileScreen(
          repository: FakeRepository(me: _me)..avatars['me'] = avatarMan1,
          auth: AuthService(),
          me: _me,
        ),
    's_call': () => CallView(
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
    's_blocked': () => BlockedUsersScreen(repository: FakeRepository(me: _me)),
  };

  for (final dark in <bool>[false, true]) {
    final String suffixB = dark ? 'dark' : 'light';
    testWidgets('s_settings_bottom $suffixB', skip: !_fontsReady,
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await preloadAvatarImages(tester);
      await tester.pumpWidget(_wrap(
        dark: dark,
        home: SettingsScreen(
          repository: _chatsRepo(),
          auth: AuthService(),
          me: _me,
        ),
      ));
      await tester.pumpAndSettle();
      // ننزل لآخر القائمة عشان التذييل وزر الخروج يبانوا.
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/s_settings_bottom_$suffixB.png'),
      );
    });
  }

  for (final dark in <bool>[false, true]) {
    final suffix = dark ? 'dark' : 'light';
    for (final entry in screens.entries) {
      testWidgets('${entry.key} $suffix', skip: !_fontsReady, (tester) async {
        await shoot(
          tester,
          '${entry.key}_$suffix',
          dark: dark,
          build: entry.value,
          settle: !animated.contains(entry.key),
        );
      });
    }
  }
}
