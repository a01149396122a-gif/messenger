import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// لقطات «قبل/بعد» لسطح المجموعات: 412 عرض، الوضع الداكن بس.
///
/// flutter test test/group_parity_render_test.dart --update-goldens
///
/// «قبل» بيتصوّر من الفرع الأصلي في worktree تاني بنفس الملف ده (الشاشات
/// اللي كانت موجودة بس)، و«بعد» من الشجرة المعدّلة.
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

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final cairo = FontLoader('Cairo');
  var has = false;
  for (final weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    has = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (has) await cairo.load();
  final noto = File('/tmp/fonts/NotoSansArabic.ttf');
  if (noto.existsSync()) {
    final arabic = FontLoader('Noto Sans Arabic');
    arabic.addFont(
      Future<ByteData>.value(ByteData.view(noto.readAsBytesSync().buffer)),
    );
    await arabic.load();
  }
}

const ChatMemberInfo _owner = ChatMemberInfo(
  userId: 'owner',
  role: ChatRole.owner,
  username: 'sara',
  displayName: 'سارة',
);
const ChatMemberInfo _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.admin,
  username: 'abdullah',
  displayName: 'عبدالله',
);
const ChatMemberInfo _omar = ChatMemberInfo(
  userId: 'u3',
  role: ChatRole.member,
  username: 'omar',
  displayName: 'عمر',
);
const ChatMemberInfo _hala = ChatMemberInfo(
  userId: 'u4',
  role: ChatRole.reader,
  username: 'hala',
  displayName: 'هالة',
);

ChatSummary _group() => const ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.admin,
      seq: 12,
      members: <ChatMemberInfo>[_owner, _me, _omar, _hala],
      lastMessageText: 'تمام',
    ).copyWith(lastMessageAt: DateTime(2026, 12, 20, 22, 40));

const List<ContactMatch> _contacts = <ContactMatch>[
  ContactMatch(
    userId: 'u-sara',
    username: 'sara',
    displayName: 'سارة',
    contactName: 'سارة',
  ),
  ContactMatch(
    userId: 'u-omar',
    username: 'omar',
    displayName: 'عمر',
    contactName: 'عمر',
  ),
  ContactMatch(
    userId: 'u-hala',
    username: 'hala',
    displayName: 'هالة',
    contactName: 'هالة',
  ),
];

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> shoot(WidgetTester tester, String name, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(home));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/parity/$name.png'),
    );
  }

  testWidgets('معلومات المجموعة — داكن 412', (tester) async {
    final chat = _group();
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    await shoot(
      tester,
      'group_info_dark',
      GroupInfoScreen(
        repository: repo,
        chat: chat,
        me: const AppUser(
          id: 'me',
          username: 'abdullah',
          displayName: 'عبدالله',
          onboarded: true,
        ),
      ),
    );
  });

  testWidgets('مجموعة جديدة — اختيار الأعضاء — داكن 412', (tester) async {
    final repo = FakeRepository();
    await shoot(
      tester,
      'new_group_members_dark',
      NewGroupScreen(
        repository: repo,
        me: repo.me,
        contactsLoader: (_) async => _contacts,
      ),
    );
  });

  testWidgets('مجموعة جديدة — الاسم — داكن 412', (tester) async {
    final repo = FakeRepository();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(NewGroupScreen(
      repository: repo,
      me: repo.me,
      contactsLoader: (_) async => _contacts,
    )));
    await tester.pumpAndSettle();
    // نكمّل للخطوة التانية: اختيار عضوين وكتابة الاسم.
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عمر'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-group-next')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شلة الشغل');
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/parity/new_group_name_dark.png'),
    );
  });
}
