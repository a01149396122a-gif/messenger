// لقطات عارض المحادثة (412 داكن): واحدة بميديا وواحدة بعد الحظر.
// بتتكتب PNG من RenderRepaintBoundary — مفيش golden comparison.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/admin_chat_viewer_screen.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _dir = 'test/shots/admin_console';

class _ShotAdmin implements AdminRepository {
  final List<String> calls = <String>[];

  List<AdminChatMessage> page = <AdminChatMessage>[
    AdminChatMessage(
      id: 'm3',
      createdAt: DateTime(2026, 12, 24, 10, 42),
      senderId: 'u2',
      senderName: 'منى سليم',
      senderUsername: 'mona_s',
      body: 'شوف الصورة دي',
      type: 'image',
      mediaPath: 'chat-1/u2/photo.jpg',
      mediaBucket: 'chat-media',
      mediaMime: 'image/jpeg',
    ),
    AdminChatMessage(
      id: 'm2',
      createdAt: DateTime(2026, 12, 24, 10, 40),
      senderId: 'u3',
      senderName: 'كريم فتحي',
      senderUsername: 'karim_f',
      type: 'voice',
      mediaPath: 'chat-1/u3/voice.m4a',
      mediaBucket: 'chat-media',
      mediaMime: 'audio/mp4',
      durationMs: 14000,
    ),
    AdminChatMessage(
      id: 'm1',
      createdAt: DateTime(2026, 12, 24, 10, 38),
      senderId: 'u2',
      senderName: 'منى سليم',
      senderUsername: 'mona_s',
      body: 'وده كلام عادي في المحادثة',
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
  Future<AdminUserDetail?> userDetail(String userId) async => null;
  @override
  Future<void> setUserState(String userId, AdminUserState state,
      {String? reason}) async {
    calls.add('ban:$userId:${state.wire}:${reason ?? ''}');
  }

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
  await tester.pump(const Duration(milliseconds: 400));
  return boundary;
}

Future<void> _capture(
    WidgetTester tester, GlobalKey boundary, String name) async {
  final RenderRepaintBoundary render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  Directory(_dir).createSync(recursive: true);
  File('$_dir/$name.png').writeAsBytesSync(bytes!);
}

void main() {
  testWidgets('لقطة: العارض بميديا', (WidgetTester tester) async {
    final GlobalKey key = await _pump(
      tester,
      AdminChatViewerScreen(
        admin: _ShotAdmin(),
        chatId: 'chat-1',
        title: 'منى سليم · عبدالله',
      ),
    );
    await _capture(tester, key, 'chat_viewer_media_412_dark');
  });

  testWidgets('لقطة: العارض بعد الحظر', (WidgetTester tester) async {
    final _ShotAdmin admin = _ShotAdmin();
    final GlobalKey key = await _pump(
      tester,
      AdminChatViewerScreen(
        admin: admin,
        chatId: 'chat-1',
        title: 'منى سليم · عبدالله',
        canModerate: true,
      ),
    );
    await tester.tap(find.byTooltip('احظر منى سليم').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('احظر'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byType(TextField).last, 'محتوى مخالف');
    await tester.tap(find.text('كمّل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(admin.calls, isNotEmpty);
    await _capture(tester, key, 'chat_viewer_banned_412_dark');
  });

  testWidgets('لقطة: العارض للمالك (حظر + مسح)', (WidgetTester tester) async {
    final GlobalKey key = await _pump(
      tester,
      AdminChatViewerScreen(
        admin: _ShotAdmin(),
        chatId: 'chat-1',
        title: 'منى سليم · عبدالله',
        canModerate: true,
      ),
    );
    expect(find.byTooltip('امسح الرسالة'), findsWidgets);
    await _capture(tester, key, 'chat_viewer_owner_412_dark');
  });

  testWidgets('لقطة: العارض للمشرف (قراءة بس)', (WidgetTester tester) async {
    final GlobalKey key = await _pump(
      tester,
      AdminChatViewerScreen(
        admin: _ShotAdmin(),
        chatId: 'chat-1',
        title: 'منى سليم · عبدالله',
      ),
    );
    expect(find.byTooltip('امسح الرسالة'), findsNothing);
    expect(find.byTooltip('احظر منى سليم'), findsNothing);
    await _capture(tester, key, 'chat_viewer_admin_412_dark');
  });
}
