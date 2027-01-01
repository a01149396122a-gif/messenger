// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// أفاتار صف العضو في تاب «الأعضاء» = **48dp**.
///
/// المصدر: `docs/wa-reference/group-info/README.md` سطر ٢١، قسم ٢ «تاب
/// الأعضاء»، فريم `f118` — «صف العضو: أفاتار 48». قبل التعديل كان 40.
const double _expectedAvatar = 48;

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatMemberInfo _member(String id, ChatRole role, String name) => ChatMemberInfo(
      userId: id,
      role: role,
      username: id,
      displayName: name,
    );

/// جروب بأدوار مختلفة: مالك، مشرف، أنا، عضوين — واحد منهم باسم طويل.
ChatSummary _group() => ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.owner,
      seq: 12,
      members: <ChatMemberInfo>[
        _member('sara', ChatRole.owner, 'سارة'),
        _member('omar', ChatRole.admin, 'عمر'),
        _member('me', ChatRole.owner, 'عبدالله'),
        _member('mona', ChatRole.member, 'منى'),
        _member('mohamed', ChatRole.member, 'محمد عبد الرحمن السيد'),
      ],
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 20, 22, 40),
    );

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  /// بيفتح معلومات المجموعة على تاب الأعضاء (التاب الافتراضي).
  Future<void> openMembersTab(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final ChatSummary chat = _group();
    await tester.pumpWidget(_app(GroupInfoScreen(
      repository: FakeRepository(
        me: _me,
        chats: <ChatSummary>[chat],
      ),
      chat: chat,
      me: _me,
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('تاب الأعضاء: قطر أفاتار صف العضو المرسوم = 48', (tester) async {
    await openMembersTab(tester);

    final Finder rows = find.byType(GroupMemberRow);
    expect(rows, findsNWidgets(5));

    for (int i = 0; i < 5; i++) {
      final Finder avatar = find.descendant(
        of: rows.at(i),
        matching: find.byType(UserAvatar),
      );
      expect(avatar, findsOneWidget, reason: 'الصف رقم $i مالوش أفاتار');
      expect(
        tester.getSize(avatar),
        const Size(_expectedAvatar, _expectedAvatar),
        reason: 'صف العضو رقم $i: الأفاتار لازم يكون 48×48',
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('تاب الأعضاء: الأفاتار 48 مش بيطفح الصف ولا بيكسر التخطيط',
      (tester) async {
    await openMembersTab(tester);

    final Finder rows = find.byType(GroupMemberRow);
    for (int i = 0; i < 5; i++) {
      final Rect row = tester.getRect(rows.at(i));
      final Rect avatar = tester.getRect(find.descendant(
        of: rows.at(i),
        matching: find.byType(UserAvatar),
      ));

      // الصف أطول من الأفاتار (minHeight 68) والأفاتار جواه بالكامل.
      expect(row.height, greaterThanOrEqualTo(GroupInfoMetrics.rowHeight));
      expect(row.height, greaterThanOrEqualTo(_expectedAvatar));
      expect(avatar.top, greaterThanOrEqualTo(row.top - 0.01));
      expect(avatar.bottom, lessThanOrEqualTo(row.bottom + 0.01));
      expect(avatar.height, _expectedAvatar);
    }
    // أي RenderFlex overflow بيتبلّغ كاستثناء وقت الرسم.
    expect(tester.takeException(), isNull);
  });

  testWidgets('تاب الأعضاء: 48dp ثابت مع تكبير النص 1.3', (tester) async {
    await openMembersTab(tester, textScale: 1.3);

    final Finder avatar = find.descendant(
      of: find.byType(GroupMemberRow).first,
      matching: find.byType(UserAvatar),
    );
    // مقاس الأفاتار مش تابع لتكبير النص.
    expect(tester.getSize(avatar), const Size(_expectedAvatar, _expectedAvatar));
    expect(tester.takeException(), isNull);
  });
}
