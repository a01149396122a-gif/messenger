@Tags(['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// لقطات قبل/بعد لإصلاحين الفحص: وصف المجموعة للعضو، وخروج المالك الوحيد.
/// flutter test test/qa_fix_shots_test.dart --update-goldens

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
}

const AppUser _meUser = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatMemberInfo _m(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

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
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> shoot(
    WidgetTester tester,
    String name,
    ChatSummary chat, {
    String? description,
  }) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(chats: <ChatSummary>[chat]);
    if (description != null) repo.descriptions['group-1'] = description;
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: repo,
      chat: chat,
      me: _meUser,
    )));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/$name.png'),
    );
  }

  testWidgets('وصف موجود — عضو عادي', (tester) async {
    await shoot(
      tester,
      'desc_member_after',
      ChatSummary(
        id: 'group-1',
        type: ChatType.group,
        title: 'شلة الشغل',
        myRole: ChatRole.member,
        seq: 12,
        members: <ChatMemberInfo>[
          _m('owner', ChatRole.owner, 'سارة'),
          _m('me', ChatRole.member, 'عبدالله'),
          _m('omar', ChatRole.member, 'عمر'),
        ],
      ),
      description: 'شغل المكتب — كل يوم ١٠ الصبح',
    );
  });

  testWidgets('مالك وحيد — الخروج معطّل ومفسّر', (tester) async {
    await shoot(
      tester,
      'owner_exit_after',
      ChatSummary(
        id: 'group-1',
        type: ChatType.group,
        title: 'شلة الشغل',
        myRole: ChatRole.owner,
        seq: 12,
        members: <ChatMemberInfo>[
          _m('me', ChatRole.owner, 'عبدالله'),
          _m('omar', ChatRole.member, 'عمر'),
        ],
      ),
    );
  });
}
