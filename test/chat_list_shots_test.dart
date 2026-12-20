import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_photo_avatar.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// لقطة قايمة المحادثات بأفاتارات حقيقية — تتشغل بـ:
/// flutter test test/chat_list_shots_test.dart --update-goldens
String get _sdkFonts =>
    '${Platform.environment['HOME']}/sdk/flutter/bin/cache/artifacts/material_fonts';

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

Future<void> _load(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    if (!File(path).existsSync()) continue;
    loader.addFont(
      Future<ByteData>.value(
        ByteData.view(File(path).readAsBytesSync().buffer),
      ),
    );
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  await _load('MaterialIcons', <String>['$_sdkFonts/MaterialIcons-Regular.otf']);
  await _load('Roboto', <String>[
    '$_sdkFonts/Roboto-Regular.ttf',
    '$_sdkFonts/Roboto-Medium.ttf',
    '$_sdkFonts/Roboto-Bold.ttf',
  ]);
  await _load('Noto Sans Arabic', <String>['/tmp/fonts/NotoSansArabic.ttf']);
}

const String _sara = 'test/assets/avatars/sara.jpg';
const String _abdullah = 'test/assets/avatars/abdullah.jpg';
const String _group = 'test/assets/avatars/group.jpg';

ChatSummary _chat({
  required String id,
  required String title,
  required String friendName,
  String? photo,
  String preview = 'تمام، نتقابل بكره',
  int unread = 0,
  bool group = false,
  DateTime? lastAt,
  String lastSender = 'friend',
}) =>
    ChatSummary(
      id: id,
      type: group ? ChatType.group : ChatType.direct,
      title: group ? title : '',
      myRole: ChatRole.owner,
      seq: 5,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'friend',
          role: ChatRole.member,
          username: friendName,
          displayName: friendName,
          // الصورة بقت من بروفايل العضو (profiles_public.avatar_url).
          avatarUrl: group ? null : photo,
        ),
        // عضو تالت في الشلة: المعاينة بتطلع «اسم العضو: ...».
        if (group)
          const ChatMemberInfo(
            userId: 'mona',
            role: ChatRole.member,
            username: 'mona',
            displayName: 'منى',
          ),
      ],
      lastMessageText: preview,
      lastMessageAt: lastAt ?? DateTime(2026, 12, 20, 21, 44),
      lastSenderId: lastSender,
      unreadCount: unread,
      photoUrl: photo,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ChatPhotoAvatar.debugImages = <String, ImageProvider<Object>>{
      _sara: MemoryImage(File(_sara).readAsBytesSync()),
      _abdullah: MemoryImage(File(_abdullah).readAsBytesSync()),
      _group: MemoryImage(File(_group).readAsBytesSync()),
    };
  });

  tearDown(() {
    ChatPhotoAvatar.debugImages = null;
  });

  Future<void> shoot(WidgetTester tester, String name, {required bool dark}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[
        _chat(
          id: 'c1',
          title: 'سارة',
          friendName: 'سارة',
          photo: _sara,
          preview: 'تمام، نتقابل بكره',
          // وقت سارة 10:32 النهاردة، ومفيش شارة غير مقروء.
          lastAt: DateTime(2026, 12, 20, 10, 32),
        ),
        _chat(
          id: 'c2',
          title: 'الشلة',
          friendName: 'الشلة',
          photo: _group,
          preview: 'أنا جاي',
          group: true,
          lastSender: 'mona',
        ),
        _chat(
          id: 'c3',
          title: 'عبدالله',
          friendName: 'عبدالله',
          photo: _abdullah,
          preview: 'ابعتلي الملف لما تخلص',
          // آخر رسالة مني: علامتي قراءة قبل المعاينة.
          lastSender: 'me',
        ),
        // من غير صورة: أول حرفين بلون الاسم.
        _chat(id: 'c4', title: 'منى', friendName: 'منى', preview: 'أهلاً'),
      ],
    );

    final base = dark ? AppTheme.dark() : AppTheme.light();
    final textTheme = base.textTheme.apply(fontFamily: 'Noto Sans Arabic');
    final theme = base.copyWith(
      textTheme: textTheme,
      // عنوان الـAppBar جاي من appBarTheme، فلازم ياخد نفس الخط.
      appBarTheme: base.appBarTheme.copyWith(
        titleTextStyle: textTheme.titleLarge,
      ),
      extensions: <ThemeExtension<dynamic>>[
        dark ? AppTokens.dark : AppTokens.light,
        dark ? AppChatColors.dark : AppChatColors.light,
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        theme: theme,
        home: ChatListScreen(
          repository: repo,
          auth: AuthService(),
          me: const AppUser(
            id: 'me',
            username: 'abdullah',
            displayName: 'عبدالله',
            onboarded: true,
          ),
        ),
      ),
    );
    for (final image in ChatPhotoAvatar.debugImages!.values) {
      await tester.runAsync(
        () => precacheImage(image, tester.element(find.byType(ChatListScreen))),
      );
    }
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/list_$name.png'),
    );
  }

  testWidgets('قايمة المحادثات — ليلي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'dark', dark: true);
  });

  testWidgets('قايمة المحادثات — نهاري', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'light', dark: false);
  });
}
