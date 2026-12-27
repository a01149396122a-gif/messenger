// لقطات العارض قبل/بعد على 360 و412 (بدون golden comparison).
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

const String _prefix = String.fromEnvironment('PREFIX', defaultValue: 'after');

class _ShotAdmin implements AdminRepository {
  @override
  Future<bool> isAdmin() async => true;
  @override
  Future<String> myRole() async => 'owner';
  @override
  Future<List<AdminChatMessage>> chatMessages(String chatId,
          {DateTime? before, int limit = 50}) async =>
      <AdminChatMessage>[
        AdminChatMessage(
          id: 'm4',
          createdAt: DateTime(2026, 12, 21, 23, 41),
          senderId: 'u2',
          senderName: 'Statustest',
          senderUsername: 'statustest',
          body: 'M-fg_chat2-50902753154',
        ),
        AdminChatMessage(
          id: 'm3',
          createdAt: DateTime(2026, 12, 21, 23, 39),
          senderId: 'me',
          senderName: 'عبدالله',
          senderUsername: 'vip',
          body: 'تمام، وصلت',
        ),
        AdminChatMessage(
          id: 'm2',
          createdAt: DateTime(2026, 12, 21, 23, 38),
          senderId: 'u2',
          senderName: 'Statustest',
          senderUsername: 'statustest',
          body: 'شوف الصورة دي',
          type: 'image',
          mediaPath: 'chat-1/u2/photo.jpg',
          mediaBucket: 'chat-media',
          mediaMime: 'image/jpeg',
        ),
        AdminChatMessage(
          id: 'm1',
          createdAt: DateTime(2026, 12, 21, 23, 37),
          senderId: 'u2',
          senderName: 'Statustest',
          senderUsername: 'statustest',
          type: 'voice',
          mediaPath: 'chat-1/u2/voice.m4a',
          mediaBucket: 'chat-media',
          mediaMime: 'audio/mp4',
          durationMs: 14000,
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

Future<void> _shot(WidgetTester tester, double w, String name) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = Size(w, 780);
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
        home: AdminChatViewerScreen(
          admin: _ShotAdmin(),
          chatId: 'chat-1',
          title: 'أصحابي',
          canModerate: true,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  final RenderRepaintBoundary render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  Directory('/tmp/shots').createSync(recursive: true);
  File('/tmp/shots/${_prefix}_${name}_${w.round()}.png')
      .writeAsBytesSync(bytes!);
}

void main() {
  testWidgets('shot 360', (WidgetTester tester) async {
    await _shot(tester, 360, 'viewer');
  });
  testWidgets('shot 412', (WidgetTester tester) async {
    await _shot(tester, 412, 'viewer');
  });
}
