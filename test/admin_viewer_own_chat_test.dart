// «افتحها عادي» في عارض المراجعة: الزر بيظهر لمحادثة المالك وبيشغّل
// الـcallback فعلًا (مش زينة). العارض نفسه مش بيعرف يفتح الشات،
// فاللي بيحقن الـcallback هو اللي بيوصّله لشاشة المحادثة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/admin_chat_viewer_screen.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Admin implements AdminRepository {
  @override
  Future<bool> isAdmin() async => true;
  @override
  Future<String> myRole() async => 'owner';
  @override
  Future<List<AdminChatMessage>> chatMessages(String chatId,
          {DateTime? before, int limit = 50}) async =>
      <AdminChatMessage>[
        AdminChatMessage(
          id: 'm1',
          createdAt: DateTime(2026, 12, 21, 23, 41),
          senderId: 'u2',
          senderName: 'Statustest',
          senderUsername: 'statustest',
          body: 'أهلا',
        ),
      ];
  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async =>
      const <AdminUser>[];
  @override
  Future<AdminUserDetail?> userDetail(String userId) async => null;
  @override
  Future<void> setUserState(String userId, AdminUserState state,
      {String? reason}) async {}
  @override
  Future<int> clearSessions(String userId) async => 0;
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
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async =>
      const <AdminAccessEntry>[];
  @override
  Future<void> deleteMessage(String messageId, {String? reason}) async {}
  @override
  Future<void> blockPhone(String phone, {String? reason}) async {}
  @override
  Future<void> unblockPhone(String phone) async {}
  @override
  Future<List<BlockedPhone>> blockedPhones() async => const <BlockedPhone>[];
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('محادثة المالك: زر «افتحها عادي» بيظهر وبيشتغل', (t) async {
    int opened = 0;
    await _pump(
      t,
      AdminChatViewerScreen(
        admin: _Admin(),
        chatId: 'chat-1',
        title: 'أصحابي',
        isOwnChat: true,
        onOpenNormal: () => opened++,
      ),
    );
    expect(find.text('دي محادثة من محادثاتك — الشاشة دي للمراجعة بس'),
        findsOneWidget);
    // شريط المراجعة مش بيظهر لمحادثة المالك.
    expect(find.text('وضع المراجعة — قراءة فقط، والوصول متسجّل'), findsNothing);
    await t.tap(find.text('افتحها عادي'));
    await t.pump();
    expect(opened, 1);
  });

  testWidgets('محادثة حد تاني: شريط المراجعة ظاهر ومفيش زر', (t) async {
    await _pump(
      t,
      AdminChatViewerScreen(admin: _Admin(), chatId: 'chat-1', title: 'أصحابي'),
    );
    expect(find.text('وضع المراجعة — قراءة فقط، والوصول متسجّل'),
        findsOneWidget);
    expect(find.text('افتحها عادي'), findsNothing);
  });
}
