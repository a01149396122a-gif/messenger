@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

/// لقطات الخط والشكل: قايمة المحادثات، المحادثة، وشيت المرفقات — نهاري وليلي.
///
/// بتترسم بنفس الثيم الحقيقي للتطبيق (من غير أي عائلة خط مفروضة)، فلو
/// التطبيق بيشحن خط عربي (Cairo) اللقطات بتوريه، ولو مفيش خط بيشحن
/// بتوريه بخط عربي افتراضي زي الجهاز.
///
/// بيتشغل بـ:
///   flutter test test/typography_shots_test.dart --update-goldens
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

/// خط التطبيق المشحون (Cairo). لو التطبيق مش بيشحن خط، الاختبار بيكمّل
/// بخط عربي افتراضي عشان اللقطة تبان بدل مربعات.
const String _appFontFamily = 'Cairo';
const List<String> _appFontWeights = <String>[
  'Regular',
  'Medium',
  'SemiBold',
  'Bold',
];

File _appFontFile(String weight) =>
    File('assets/fonts/cairo/Cairo-$weight.ttf');

/// خط عربي افتراضي (بديل خط النظام في بيئة الاختبار).
File get _fallbackArabic => File('/tmp/fonts/NotoSansArabic.ttf');

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    _fallbackArabic.existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }

  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (_fallbackArabic.existsSync()) {
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(_fallbackArabic.readAsBytesSync().buffer)),
    );
  }
  await roboto.load();

  // الخط المشحون مع التطبيق، لو موجود.
  final appFont = FontLoader(_appFontFamily);
  var hasAppFont = false;
  for (final weight in _appFontWeights) {
    final file = _appFontFile(weight);
    if (!file.existsSync()) continue;
    hasAppFont = true;
    appFont.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (hasAppFont) await appFont.load();

  // خط الاختبار الافتراضي بيرسم مربعات لأي نص من غير عائلة خط.
  final fallback = FontLoader('FlutterTest');
  if (_fallbackArabic.existsSync()) {
    fallback.addFont(
      Future<ByteData>.value(ByteData.view(_fallbackArabic.readAsBytesSync().buffer)),
    );
  }
  await fallback.load();

  final noto = FontLoader('Noto Sans Arabic');
  if (_fallbackArabic.existsSync()) {
    noto.addFont(
      Future<ByteData>.value(ByteData.view(_fallbackArabic.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  avatarUrl: avatarMan1,
  onboarded: true,
);

ChatSummary _direct({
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
      lastMessageAt: DateTime(2026, 12, 20, 21, 40).subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository _chatsRepo() => FakeRepository(
      me: _me,
      chats: <ChatSummary>[
        _direct(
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
          lastMessageAt: DateTime(2026, 12, 20, 21, 31),
          lastSenderId: 'omar',
        ),
        _direct(
          id: 'c2',
          uid: 'mona',
          name: 'منى',
          avatar: avatarWoman2,
          preview: 'ابعتلي الملف لما تخلص',
          minutes: 40,
        ),
        _direct(
          id: 'c3',
          uid: 'khaled',
          name: 'خالد',
          preview: 'أبشر',
          minutes: 120,
        ),
      ],
    );

ChatSummary _chatSummary() => ChatSummary(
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
    me: _me,
    chats: <ChatSummary>[_chatSummary()],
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
  // تاريخ ثابت: التسمية بتطلع تاريخ بدل وقت نسبي فاللقطة مستقرة.
  repo.lastSeen['friend'] = DateTime(2020, 1, 2, 21, 42);
  repo.readCeiling = 6;
  return repo;
}

Widget _app({required bool dark, required Widget home}) {
  final theme = dark ? AppTheme.dark() : AppTheme.light();
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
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
    required Widget Function() build,
    Future<void> Function(WidgetTester tester)? after,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_app(dark: dark, home: build()));
    await tester.pumpAndSettle();
    if (after != null) {
      await after(tester);
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/$name.png'),
    );
  }

  final screens = <String, Widget Function()>{
    'typo_chats': () => ChatListScreen(
          repository: _chatsRepo(),
          auth: AuthService(),
          me: _me,
        ),
    'typo_chat': () => ChatScreen(
          repository: _chatRepo(),
          me: _me,
          chat: _chatSummary(),
        ),
    'typo_attach': () => ChatScreen(
          repository: _chatRepo(),
          me: _me,
          chat: _chatSummary(),
        ),
  };

  for (final dark in <bool>[false, true]) {
    final suffix = dark ? 'dark' : 'light';
    for (final entry in screens.entries) {
      testWidgets('${entry.key} $suffix', skip: !_fontsReady, (tester) async {
        await shoot(
          tester,
          '${entry.key}_$suffix',
          dark: dark,
          build: entry.value,
          after: entry.key == 'typo_attach'
              ? (tester) async {
                  await tester.tap(find.byIcon(Icons.attach_file_rounded).first);
                }
              : null,
        );
      });
    }
  }
}
