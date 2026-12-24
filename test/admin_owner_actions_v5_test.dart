// v5: الحظر/المسح للمالك بس، ومسح رسالة مخالفة من العارض.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/admin_chat_viewer_screen.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/features/admin/admin_user_detail_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OwnerAdmin implements AdminRepository {
  final List<String> calls = <String>[];

  List<AdminChatMessage> page = <AdminChatMessage>[
    AdminChatMessage(
      id: 'm1',
      createdAt: DateTime(2026, 12, 24, 10),
      senderId: 'u2',
      senderName: 'منى سليم',
      senderUsername: 'mona_s',
      body: 'محتوى مخالف',
    ),
  ];

  @override
  Future<bool> isAdmin() async => true;
  @override
  Future<String> myRole() async => 'owner';
  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async =>
      const <AdminUser>[];
  @override
  Future<AdminUserDetail?> userDetail(String userId) async => AdminUserDetail(
        user: const AdminUser(
          id: 'u2',
          displayName: 'منى سليم',
          username: 'mona_s',
        ),
        chats: 3,
        devices: 1,
      );
  @override
  Future<void> setUserState(String userId, AdminUserState state,
      {String? reason}) async {
    calls.add('ban:$userId');
  }

  @override
  Future<int> clearSessions(String userId) async {
    calls.add('sessions:$userId');
    return 0;
  }

  @override
  Future<AdminStats> stats() async => const AdminStats();
  @override
  Future<AdminRemoteConfig> loadConfig() async =>
      const AdminRemoteConfig(version: 1);
  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async =>
      const AdminRemoteConfig(version: 2);
  @override
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async =>
      const <AdminChatHit>[];
  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async =>
      page;
  @override
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async =>
      const <AdminAccessEntry>[];
  @override
  Future<void> deleteMessage(String messageId, {String? reason}) async {
    calls.add('delete:$messageId:${reason ?? ''}');
    page = <AdminChatMessage>[
      for (final AdminChatMessage m in page)
        if (m.id == messageId)
          AdminChatMessage(
            id: m.id,
            createdAt: m.createdAt,
            senderId: m.senderId,
            senderName: m.senderName,
            body: m.body,
            deletedAt: DateTime(2026, 12, 24, 11),
          )
        else
          m,
    ];
  }

  @override
  Future<void> blockPhone(String phone, {String? reason}) async {
    calls.add('blockPhone:$phone');
  }

  @override
  Future<void> unblockPhone(String phone) async {}
  @override
  Future<List<BlockedPhone>> blockedPhones() async => const <BlockedPhone>[];
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('المشرف مابيشوفش زرار الحظر ولا المسح في العارض',
      (WidgetTester tester) async {
    final _OwnerAdmin admin = _OwnerAdmin();
    await _pump(
      tester,
      AdminChatViewerScreen(admin: admin, chatId: 'c1'),
    );
    expect(find.byTooltip('احظر منى سليم'), findsNothing);
    expect(find.byTooltip('امسح الرسالة'), findsNothing);
    expect(admin.calls, isEmpty, reason: 'مفيش أي إجراء اتنفذ لوحده');
  });

  testWidgets('المشرف مابيشوفش أزرار الحظر في تفاصيل المستخدم',
      (WidgetTester tester) async {
    await _pump(
      tester,
      AdminUserDetailScreen(admin: _OwnerAdmin(), userId: 'u2'),
    );
    expect(find.text('حظر الحساب'), findsNothing);
    expect(find.text('تعليق الحساب'), findsNothing);
    expect(find.text('مسح الجلسات'), findsNothing);
    expect(find.textContaining('للمالك بس'), findsOneWidget);
  });

  testWidgets('المالك بيمسح رسالة: نداء واحد والرسالة بتتغيّر',
      (WidgetTester tester) async {
    final _OwnerAdmin admin = _OwnerAdmin();
    await _pump(
      tester,
      AdminChatViewerScreen(
        admin: admin,
        chatId: 'c1',
        canModerate: true,
      ),
    );
    expect(find.byTooltip('امسح الرسالة'), findsOneWidget);
    await tester.tap(find.byTooltip('امسح الرسالة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('تمسح الرسالة؟'), findsOneWidget);
    await tester.tap(find.text('امسح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField).last, 'محتوى مخالف');
    await tester.tap(find.text('كمّل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(admin.calls, <String>['delete:m1:محتوى مخالف'],
        reason: 'مسح الرسالة مايبعتش أي حاجة تانية');
    expect(find.text('اتمسحت للمخالفة'), findsOneWidget);
    expect(find.byTooltip('امسح الرسالة'), findsNothing);
  });

  testWidgets('الحظر مابيتنفذش تلقائي في العارض للمالك',
      (WidgetTester tester) async {
    final _OwnerAdmin admin = _OwnerAdmin();
    await _pump(
      tester,
      AdminChatViewerScreen(
        admin: admin,
        chatId: 'c1',
        canModerate: true,
      ),
    );
    expect(find.byTooltip('احظر منى سليم'), findsOneWidget);
    expect(admin.calls, isEmpty);
  });
}
