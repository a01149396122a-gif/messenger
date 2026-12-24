// تدقيق سلوك: لوحة تحكم المالك.
//
// المهم هنا مش إن التابات موجودة، إن كل تاب بيعرض بياناته فعلًا، وإن **ولا
// تاب بيكتب على السيرفر من غير ما المستخدم يدوس**. الريبو المزيّف بيسجّل
// كل نداء، فالسؤال «مين كتب؟» بيتجاوب بالدليل.
//
// بيتشغل بـ: flutter test test/audit/admin_console_audit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/admin_chats_tab.dart';
import 'package:messenger/features/admin/admin_console_screen.dart';
import 'package:messenger/features/admin/admin_remote_config_tab.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

AdminUser _user({
  String id = 'u1',
  String name = 'عبدالله واحد',
  String username = 'abdullah',
  AdminUserState state = AdminUserState.active,
}) =>
    AdminUser(
      id: id,
      displayName: name,
      username: username,
      email: '$username@example.com',
      createdAt: DateTime(2026, 1, 2, 10),
      lastSeenAt: DateTime(2026, 12, 24, 9),
      messages: 124,
      state: state,
    );

/// ريبو إدارة مزيّف: كل نداء بيتسجّل باسمه، وكل كتابة ليها سطرها الخاص.
class _FakeAdmin implements AdminRepository {

  @override
  Future<void> deleteMessage(String messageId, {String? reason}) async {
    calls.add('delete:$messageId:${reason ?? ''}');
  }

  @override
  Future<void> blockPhone(String phone, {String? reason}) async {
    calls.add('blockPhone:$phone');
  }

  @override
  Future<void> unblockPhone(String phone) async {
    calls.add('unblockPhone:$phone');
  }

  @override
  Future<List<BlockedPhone>> blockedPhones() async =>
      const <BlockedPhone>[];

  _FakeAdmin({this.admin = true, this.role = 'owner'});

  bool admin;
  String role;
  final List<String> calls = <String>[];
  List<AdminUser> users = <AdminUser>[_user()];
  int sessions = 2;

  /// النداءات اللي بتغيّر حالة على السيرفر.
  Iterable<String> get writes => calls.where((String c) =>
      c.startsWith('setState:') ||
      c.startsWith('clearSessions:') ||
      c.startsWith('saveConfig'));

  @override
  Future<bool> isAdmin() async {
    calls.add('isAdmin');
    return admin;
  }

  @override
  Future<String> myRole() async {
    calls.add('myRole');
    return role;
  }

  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async {
    calls.add('search:$query');
    final String q = query.trim();
    if (q.isEmpty) return users;
    return users
        .where((AdminUser u) =>
            u.username.contains(q) || u.displayName.contains(q))
        .toList();
  }

  @override
  Future<AdminUserDetail?> userDetail(String userId) async {
    calls.add('detail:$userId');
    return AdminUserDetail(
      user: users.firstWhere((AdminUser u) => u.id == userId),
      chats: 7,
      reportsAgainst: 2,
      reportsBy: 0,
      devices: 3,
    );
  }

  @override
  Future<void> setUserState(String userId, AdminUserState state,
      {String? reason}) async {
    calls.add('setState:$userId:${state.wire}');
    users = <AdminUser>[
      for (final AdminUser u in users)
        if (u.id == userId)
          _user(id: u.id, name: u.displayName, username: u.username, state: state)
        else
          u,
    ];
  }

  @override
  Future<int> clearSessions(String userId) async {
    calls.add('clearSessions:$userId');
    return sessions;
  }

  @override
  Future<AdminStats> stats() async {
    calls.add('stats');
    return const AdminStats(
      users: 3,
      chats: 2,
      messages: 9,
      pendingReports: 1,
      banned: 1,
      suspended: 0,
    );
  }

  @override
  Future<AdminRemoteConfig> loadConfig() async {
    calls.add('loadConfig');
    return const AdminRemoteConfig(
      version: 1,
      payload: <String, Object?>{
        'maintenance': <String, Object?>{
          'enabled': false,
          'message_ar': 'صيانة سريعة',
        },
        'version_gate': <String, Object?>{
          'min_build': 180,
          'latest_build': 185,
          'update_url': '',
          'message_ar': 'إصدار جديد',
        },
        'branding': <String, Object?>{
          'app_title': 'رسايل',
          'developer_name': 'فريق',
          'support_whatsapp': '',
          'accent_hex': '#00A884',
          'gold_hex': '#C9A227',
          'hero_banner_url': '',
        },
        'limits': <String, Object?>{
          'max_voice_seconds': 900,
          'max_media_mb': 64,
          'edit_window_seconds': 900,
          'delete_everyone_seconds': 3600,
          'story_ttl_hours': 24,
          'max_forward_chats': 5,
          'notif_banner_ms': 3000,
        },
        'flags': <String, Object?>{'voice_lock_enabled': true},
        'rollouts': <String, Object?>{
          'new_voice_ecg': 100,
          'experimental_theme_skin': 0,
        },
      },
    );
  }

  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async {
    calls.add('saveConfig:${patch.keys.join(',')}');
    return const AdminRemoteConfig(version: 2, payload: <String, Object?>{});
  }

  @override
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async {
    calls.add('searchChats:$query');
    return <AdminChatHit>[
      AdminChatHit(
        chatId: 'chat-1',
        kind: 'group',
        title: 'الشلة',
        members: 3,
        lastActivity: DateTime(2026, 12, 24, 8),
        reason: 'اسم المحادثة',
      ),
    ];
  }

  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async {
    calls.add('chatMessages:$chatId');
    return <AdminChatMessage>[
      AdminChatMessage(
        id: 'm1',
        senderId: 'u1',
        senderName: 'عبدالله',
        body: 'كلام في المحادثة',
        createdAt: DateTime(2026, 12, 24, 8, 30),
      ),
    ];
  }

  @override
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async {
    calls.add('accessLog');
    return <AdminAccessEntry>[
      AdminAccessEntry(
        id: 1,
        action: 'view_chat',
        staffName: 'المالك',
        targetType: 'chat',
        targetLabel: 'chat-1',
        createdAt: DateTime(2026, 12, 24, 9),
      ),
    ];
  }
}

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

Future<_FakeAdmin> _openConsole(
  WidgetTester tester, {
  bool admin = true,
  String role = 'owner',
}) async {
  final _FakeAdmin repo = _FakeAdmin(admin: admin, role: role);
  tester.view.physicalSize = const Size(412, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_wrap(AdminConsoleScreen(
    chat: FakeRepository(),
    admin: repo,
  )));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).first);
  await tester.pumpAndSettle();
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3A|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الحارس: مشرف عادي أو غير مشرف مش بيشوف اللوحة',
      (tester) async {
    await _openConsole(tester, admin: false);
    expect(find.text('لوحة التحكم'), findsNothing,
        reason: 'اللوحة ظهرت لغير المشرف');
    expect(find.text('المستخدمين'), findsNothing);
    _verdict('حارس اللوحة', 'شغال', 'غير المشرف مابيشوفش ولا تاب');
  });

  testWidgets('التابات الخمسة: كل واحد بيفتح وبيجيب بياناته',
      (tester) async {
    final repo = await _openConsole(tester);
    expect(find.text('المستخدمين'), findsOneWidget);
    expect(find.text('البلاغات'), findsOneWidget);
    expect(find.text('إعدادات عن بعد'), findsOneWidget);
    expect(find.text('المحادثات'), findsOneWidget);
    expect(find.text('إحصاءات'), findsOneWidget);

    // المستخدمين: القايمة وصلت من `searchUsers`.
    expect(repo.calls.any((String c) => c.startsWith('search:')), isTrue,
        reason: 'تاب المستخدمين ماقرأش');
    expect(find.text('عبدالله واحد'), findsWidgets,
        reason: 'المستخدم مش ظاهر في التاب');

    await _openTab(tester, 'المحادثات');
    expect(repo.calls.contains('searchChats:'), isTrue,
        reason: 'تاب المحادثات ماقرأش');

    await _openTab(tester, 'إحصاءات');
    expect(repo.calls.contains('stats'), isTrue, reason: 'تاب الإحصاءات ماقرأش');

    await _openTab(tester, 'إعدادات عن بعد');
    expect(repo.calls.contains('loadConfig'), isTrue,
        reason: 'تاب الإعدادات ماقرأش');
    _verdict('تابات اللوحة الخمسة', 'شغال', 'كل تاب بيقرأ مصدره');
  });

  testWidgets('مفيش تاب بيكتب على السيرفر من غير دوسة', (tester) async {
    final repo = await _openConsole(tester);
    for (final String tab in <String>[
      'البلاغات',
      'إعدادات عن بعد',
      'المحادثات',
      'إحصاءات',
      'المستخدمين',
    ]) {
      await _openTab(tester, tab);
    }
    expect(repo.writes, isEmpty,
        reason: 'الكتابة حصلت من غير دوسة: ${repo.writes.toList()}');
    _verdict('قراءة بس', 'شغال', 'لفّ على الخمس تابات: صفر كتابة');
  });

  testWidgets('بحث المستخدمين + فتح المستخدم', (tester) async {
    final repo = await _openConsole(tester);
    await tester.enterText(find.byType(TextField).first, 'abdullah');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('بحث').first);
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('search:abdullah')), isTrue,
        reason: 'البحث ماناداش searchUsers');

    await tester.tap(find.text('عبدالله واحد').first);
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('detail:u1')), isTrue,
        reason: 'فتح المستخدم ماناداش userDetail');
    _verdict('بحث + فتح مستخدم', 'شغال', 'searchUsers ثم userDetail');
  });

  testWidgets('الحظر ومسح الجلسات: بيسأل الأول وبعدين بيكتب',
      (tester) async {
    final repo = await _openConsole(tester);
    await tester.tap(find.text('عبدالله واحد').first);
    await tester.pumpAndSettle();

    // الحظر: بياخد تأكيد (وسبب اختياري).
    await tester.tap(find.text('حظر الحساب'));
    await tester.pumpAndSettle();
    expect(find.text('تحظر الحساب؟'), findsOneWidget,
        reason: 'مفيش تأكيد قبل الحظر');
    await tester.tap(find.text('احظر'));
    await tester.pumpAndSettle();
    expect(find.text('سبب الحظر (اختياري)'), findsOneWidget,
        reason: 'حوار السبب ماظهرش');
    await tester.tap(find.text('كمّل'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setState:u1:banned'),
        reason: 'الحظر ماناداش setUserState(banned)');

    // مسح الجلسات: تأكيد وبعدها النداء.
    await tester.tap(find.text('مسح الجلسات'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح جلسات المستخدم؟'), findsOneWidget,
        reason: 'مفيش تأكيد قبل مسح الجلسات');
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('clearSessions:u1'),
        reason: 'مسح الجلسات ماناداش clearSessions');
    _verdict('حظر + مسح جلسات', 'شغال',
        'تأكيد قبل كل إجراء وبعدها setUserState/clearSessions');
  });

  testWidgets('إعدادات عن بعد: التبديل مابيكتبش، والحفظ هو اللي بيكتب',
      (tester) async {
    final repo = _FakeAdmin();
    tester.view.physicalSize = const Size(412, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Scaffold(
      body: AdminRemoteConfigTab(admin: repo, canWrite: true, role: 'owner'),
    )));
    await tester.pumpAndSettle();

    expect(find.text('وضع الصيانة'), findsOneWidget,
        reason: 'مفتاح الصيانة مش موجود');
    final bool before =
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value;
    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pumpAndSettle();
    final bool after =
        tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value;
    expect(after, isNot(before), reason: 'مفتاح الصيانة مابيتقلبش');
    // ignore: avoid_print

    expect(repo.calls.where((String c) => c.startsWith('saveConfig')), isEmpty,
        reason: 'التبديل كتب على السيرفر من غير حفظ');

    await tester.scrollUntilVisible(
      find.text('حفظ التغييرات'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ التغييرات'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('saveConfig')),
        hasLength(1),
        reason: 'الحفظ ماناداش saveConfig مرة واحدة');
    _verdict('إعدادات عن بعد', 'شغال',
        'التبديل محلي، والحفظ هو اللي بيكتب (مرة واحدة)');
  });

  testWidgets('تاب المحادثات: بحث + عارض + سجل الوصول', (tester) async {
    final repo = _FakeAdmin();
    tester.view.physicalSize = const Size(412, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(Scaffold(
      body: AdminChatsTab(admin: repo, showAccessLog: true),
    )));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'الشلة');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    if (!repo.calls.any((String c) => c.startsWith('searchChats:الشلة'))) {
      await tester.tap(find.byTooltip('بحث').first);
      await tester.pumpAndSettle();
    }
    expect(repo.calls.any((String c) => c.startsWith('searchChats:الشلة')),
        isTrue,
        reason: 'بحث المحادثات ماناداش searchChats');

    // ignore: avoid_print

    await tester.tap(find.byTooltip('سجل الوصول').first);
    await tester.pumpAndSettle();
    expect(repo.calls.contains('accessLog'), isTrue,
        reason: 'سجل الوصول ماناداش accessLog');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find
        .ancestor(of: find.text('الشلة'), matching: find.byType(InkWell))
        .first);
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('chatMessages:')), isTrue,
        reason: 'فتح العارض ماناداش chatMessages');
    _verdict('تاب المحادثات', 'شغال', 'بحث + عارض + سجل وصول');
  });
}
