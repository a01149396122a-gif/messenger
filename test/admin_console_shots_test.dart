// لقطات لوحة التحكم على 412 داكن. بتتحفظ كـPNG في test/shots/admin_console
// من غير أي golden comparison: اللقطات مخرجات، مش مرجع بيتقارن بيه
// (الجولدِن بتتحدّث مركزيًا، والشاشات دي جديدة).
//
// بيتشغل بـ: flutter test test/admin_console_shots_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/admin_chat_viewer_screen.dart';
import 'package:messenger/features/admin/admin_console_screen.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/features/admin/admin_user_detail_screen.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const String _dir = 'test/shots/admin_console';

AdminUser _user({
  required String id,
  required String name,
  required String username,
  required String email,
  required DateTime created,
  required DateTime seen,
  required int messages,
  AdminUserState state = AdminUserState.active,
}) =>
    AdminUser(
      id: id,
      displayName: name,
      username: username,
      email: email,
      createdAt: created,
      lastSeenAt: seen,
      messages: messages,
      state: state,
    );

final List<AdminUser> _users = <AdminUser>[
  _user(
    id: 'u1',
    name: 'عبدالله واحد',
    username: 'abdullah',
    email: 'abdullah@example.com',
    created: DateTime(2026, 1, 2),
    seen: DateTime(2026, 12, 24, 4),
    messages: 1284,
  ),
  _user(
    id: 'u2',
    name: 'منى سليم',
    username: 'mona_s',
    email: 'mona@example.com',
    created: DateTime(2026, 3, 18),
    seen: DateTime(2026, 12, 23, 21),
    messages: 542,
  ),
  _user(
    id: 'u3',
    name: 'كريم فتحي',
    username: 'karim_f',
    email: 'karim@example.com',
    created: DateTime(2026, 6, 5),
    seen: DateTime(2026, 12, 20, 12),
    messages: 87,
    state: AdminUserState.banned,
  ),
  _user(
    id: 'u4',
    name: 'سارة',
    username: 'sara_92',
    email: 'sara@example.com',
    created: DateTime(2026, 9, 30),
    seen: DateTime(2026, 12, 24, 3),
    messages: 19,
    state: AdminUserState.suspended,
  ),
];

class _ShotsAdmin implements AdminRepository {
  /// كل نداء كتابة اتعمل — التستات بتتأكد إنه فاضي في مسارات القراءة.
  final List<String> calls = <String>[];


  @override
  Future<String> myRole() async => 'owner';

  @override
  Future<bool> isAdmin() async => true;

  @override
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async =>
      const <AdminChatHit>[];

  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async =>
      const <AdminChatMessage>[];

  @override
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async =>
      const <AdminAccessEntry>[];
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

  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async =>
      _users;

  @override
  Future<AdminUserDetail?> userDetail(String userId) async => AdminUserDetail(
        user: _users.first,
        chats: 14,
        reportsAgainst: 2,
        reportsBy: 1,
        devices: 3,
      );

  @override
  Future<void> setUserState(String userId, AdminUserState state,
          {String? reason}) async =>
      throw UnimplementedError();

  @override
  Future<int> clearSessions(String userId) async => 0;

  @override
  Future<AdminStats> stats() async => const AdminStats(
        users: 1284,
        chats: 3170,
        messages: 84215,
        pendingReports: 6,
        banned: 9,
        suspended: 3,
      );

  @override
  Future<AdminRemoteConfig> loadConfig() async => AdminRemoteConfig(
        version: 7,
        updatedAt: DateTime(2026, 12, 22),
        payload: const <String, Object?>{
          'maintenance': <String, Object?>{
            'enabled': false,
            'message_ar': 'نجري تحديثاً سريعاً لتحسين سرعة رسايل.',
          },
          'version_gate': <String, Object?>{
            'min_build': 180,
            'latest_build': 192,
            'update_url': '',
            'message_ar': 'إصدار جديد من رسايل متاح.',
          },
          'branding': <String, Object?>{
            'app_title': 'رسايل',
            'developer_name': 'الإمبراطور',
            'support_whatsapp': '+201120269070',
            'accent_hex': '#00E5FF',
            'gold_hex': '#FFC857',
            'hero_banner_url': '',
          },
          'limits': <String, Object?>{
            'max_voice_seconds': 600,
            'max_media_mb': 25,
            'edit_window_seconds': 900,
            'delete_everyone_seconds': 3600,
            'story_ttl_hours': 24,
            'max_forward_chats': 5,
            'notif_banner_ms': 4500,
          },
          'flags': <String, Object?>{
            'voice_lock_enabled': true,
            'stories_enabled': true,
            'calls_enabled': true,
            'stickers_enabled': true,
            'dynamic_notif_enabled': true,
            'inline_quick_reply': true,
            'registration_open': true,
          },
          'rollouts': <String, Object?>{
            'new_voice_ecg': 100,
            'experimental_theme_skin': 0,
          },
        },
      );

  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async =>
      loadConfig();
}

class _ShotsReports implements ReportsRepository {
  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async =>
      const <ContentReport>[];

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {}
}


class _ViewerAdmin implements AdminRepository {

  @override
  Future<void> deleteMessage(String messageId, {String? reason}) async {}

  @override
  Future<void> blockPhone(String phone, {String? reason}) async {}

  @override
  Future<void> unblockPhone(String phone) async {}

  @override
  Future<List<BlockedPhone>> blockedPhones() async =>
      const <BlockedPhone>[];

  @override
  Future<String> myRole() async => 'owner';

  @override
  Future<bool> isAdmin() async => true;

  @override
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async =>
      const <AdminChatHit>[];

  @override
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async =>
      const <AdminAccessEntry>[];

  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async =>
      <AdminChatMessage>[
        AdminChatMessage(
          id: 'm4',
          createdAt: DateTime(2026, 12, 24, 1, 48),
          senderId: 'u2',
          senderName: 'منى سليم',
          senderUsername: 'mona_s',
          body: 'وهو كلام عادي في المحادثة',
        ),
        AdminChatMessage(
          id: 'm3',
          createdAt: DateTime(2026, 12, 24, 1, 46),
          senderId: 'u3',
          senderName: 'كريم فتحي',
          senderUsername: 'karim_f',
          type: 'voice',
          mediaPath: 'u3/voice-1.m4a',
          mediaBucket: 'chat-media',
          mediaMime: 'audio/m4a',
          durationMs: 14000,
        ),
        AdminChatMessage(
          id: 'm2',
          createdAt: DateTime(2026, 12, 24, 1, 44),
          senderId: 'u2',
          senderName: 'منى سليم',
          senderUsername: 'mona_s',
          type: 'image',
          mediaPath: 'u2/photo-1.jpg',
          mediaBucket: 'chat-media',
          mediaMime: 'image/jpeg',
          thumbPath: 'u2/photo-1-thumb.jpg',
          body: 'شوف الصورة دي',
        ),
        AdminChatMessage(
          id: 'm1',
          createdAt: DateTime(2026, 12, 24, 1, 40),
          senderId: 'u3',
          senderName: 'كريم فتحي',
          senderUsername: 'karim_f',
          body: 'رسالة اتمسحت',
          deletedAt: DateTime(2026, 12, 24, 1, 41),
        ),
      ];

  @override
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async =>
      const <AdminUser>[];

  @override
  Future<AdminUserDetail?> userDetail(String userId) async => null;

  @override
  Future<void> setUserState(String userId, AdminUserState state,
          {String? reason}) async =>
      throw UnimplementedError();

  @override
  Future<int> clearSessions(String userId) async => 0;

  @override
  Future<AdminStats> stats() async => const AdminStats(
        users: 0,
        chats: 0,
        messages: 0,
        pendingReports: 0,
        banned: 0,
        suspended: 0,
      );

  @override
  Future<AdminRemoteConfig> loadConfig() async =>
      const AdminRemoteConfig(version: 1);

  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async =>
      loadConfig();
}

Future<GlobalKey> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final GlobalKey boundary = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: home,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  // الهيدر بيدخل بأنيميشن قصير؛ من غير الفريم ده اللقطة بتاخده شفاف.
  await tester.pump(const Duration(milliseconds: 400));
  return boundary;
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundary,
  String name,
) async {
  final RenderRepaintBoundary render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  });
  expect(bytes, isNotNull, reason: 'اللقطة $name ما اتولدتش');
  expect(bytes!.length, greaterThan(2000));
  Directory(_dir).createSync(recursive: true);
  File('$_dir/$name.png').writeAsBytesSync(bytes);
}

Future<void> _shot(
  WidgetTester tester,
  String name,
  Widget home,
) async {
  final GlobalKey boundary = await _pump(tester, home);
  await _capture(tester, boundary, name);
}

void main() {
  testWidgets('لقطة: تاب المستخدمين', (WidgetTester tester) async {
    await _shot(
      tester,
      'users_412_dark',
      AdminConsoleScreen(
        chat: FakeRepository(),
        admin: _ShotsAdmin(),
        reports: _ShotsReports(),
      ),
    );
  });

  testWidgets('لقطة: تفاصيل مستخدم', (WidgetTester tester) async {
    await _shot(
      tester,
      'user_detail_412_dark',
      AdminUserDetailScreen(
        admin: _ShotsAdmin(),
        userId: 'u1',
        initial: _users.first,
      ),
    );
  });

  testWidgets('لقطة: تاب البلاغات', (WidgetTester tester) async {
    final GlobalKey boundary = await _pump(
      tester,
      AdminConsoleScreen(
        chat: FakeRepository(),
        admin: _ShotsAdmin(),
        reports: _ShotsReports(),
      ),
    );
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('البلاغات'),
    ));
    await tester.pumpAndSettle();
    await _capture(tester, boundary, 'reports_412_dark');
  });

  testWidgets('لقطة: تاب الإعدادات عن بعد', (WidgetTester tester) async {
    final GlobalKey boundary = await _pump(
      tester,
      AdminConsoleScreen(
        chat: FakeRepository(),
        admin: _ShotsAdmin(),
        reports: _ShotsReports(),
      ),
    );
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('إعدادات عن بعد'),
    ));
    await tester.pumpAndSettle();
    await _capture(tester, boundary, 'remote_config_412_dark');
  });

  testWidgets('لقطة: تاب الإحصاءات', (WidgetTester tester) async {
    final GlobalKey boundary = await _pump(
      tester,
      AdminConsoleScreen(
        chat: FakeRepository(),
        admin: _ShotsAdmin(),
        reports: _ShotsReports(),
      ),
    );
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('إحصاءات'),
    ));
    await tester.pumpAndSettle();
    await _capture(tester, boundary, 'stats_412_dark');
  });

  testWidgets('لقطة: عارض المحادثة للمراجعة', (WidgetTester tester) async {
    await _shot(
      tester,
      'chat_viewer_412_dark',
      AdminChatViewerScreen(
        admin: _ViewerAdmin(),
        chatId: 'c1',
        title: 'منى سليم',
      ),
    );
  });
}
