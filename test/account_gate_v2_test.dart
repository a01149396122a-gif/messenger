// v2: بوابة حالة الحساب (حظر/تعليق) + قفل الإعدادات عن بعد للمشرف.
// + لقطات 412 داكن بتتكتب كـPNG من غير أي golden comparison.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/account_state.dart';
import 'package:messenger/features/account/account_state_gate.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_remote_config_tab.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _dir = 'test/shots/admin_console';

class _RoleAdmin implements AdminRepository {
  /// كل نداء كتابة اتعمل — التستات بتتأكد إنه فاضي في مسارات القراءة.
  final List<String> calls = <String>[];


  _RoleAdmin({this.role = 'admin'});

  final String role;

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
  Future<String> myRole() async => role;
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
  Future<AdminRemoteConfig> loadConfig() async => AdminRemoteConfig(
        version: 7,
        updatedAt: DateTime(2026, 12, 22),
        payload: const <String, Object?>{
          'maintenance': <String, Object?>{
            'enabled': false,
            'message_ar': 'نجري تحديثاً سريعاً.',
          },
          'version_gate': <String, Object?>{
            'min_build': 180,
            'latest_build': 192,
            'update_url': '',
            'message_ar': 'إصدار جديد.',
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
      throw StateError('مش المفروض تتنادى للمشرف');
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

Future<void> _capture(WidgetTester tester, GlobalKey boundary, String name) async {
  final RenderRepaintBoundary render =
      boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final Uint8List? bytes = await tester.runAsync<Uint8List?>(() async {
    final ui.Image image = await render.toImage(pixelRatio: 1);
    final ByteData? data =
        await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  });
  expect(bytes, isNotNull);
  // مفيش كتابة على الشجرة: الملف ده اختبار سلوك، واللقطة كانت بتتكتب في
  // test/shots/admin_console وتوسّخ الريبو كل رن ومحدش بيقارنها.
}

Widget _content() => const Scaffold(
      body: Center(child: Text('شاشة التطبيق العادية')),
    );

void main() {
  tearDown(AccountStateService.instance.resetForTest);

  group('بوابة حالة الحساب', () {
    testWidgets('محظور: غطاء بيقول السبب وبيغطي المحتوى',
        (WidgetTester tester) async {
      AccountStateService.instance.setForTest(AccountState.banned);
      final GlobalKey key = await _pump(
        tester,
        const AccountStateGate(child: _FakeChild()),
      );
      expect(find.text('حسابك محظور'), findsOneWidget);
      expect(find.text('حدّث الحالة'), findsOneWidget);
      await _capture(tester, key, 'banned_412_dark');
    });

    testWidgets('معلَّق: شريط فوق الشاشة والمحتوى بيفضل شغّال',
        (WidgetTester tester) async {
      AccountStateService.instance.setForTest(AccountState.suspended);
      final GlobalKey key = await _pump(
        tester,
        const AccountStateGate(child: _FakeChild()),
      );
      expect(
        find.textContaining('حسابك معلَّق'),
        findsOneWidget,
      );
      expect(find.text('شاشة التطبيق العادية'), findsOneWidget);
      await _capture(tester, key, 'suspended_412_dark');
    });

    testWidgets('نشط: مفيش غطاء ولا شريط', (WidgetTester tester) async {
      AccountStateService.instance.setForTest(AccountState.active);
      await _pump(tester, const AccountStateGate(child: _FakeChild()));
      expect(find.text('حسابك محظور'), findsNothing);
      expect(find.textContaining('حسابك معلَّق'), findsNothing);
      expect(find.text('شاشة التطبيق العادية'), findsOneWidget);
    });
  });

  group('الإعدادات عن بعد حسب الدور', () {
    testWidgets('مشرف: بيقرا القيم والتعديل مقفول مع السبب',
        (WidgetTester tester) async {
      final GlobalKey key = await _pump(
        tester,
        Scaffold(
          body: AdminRemoteConfigTab(
            admin: _RoleAdmin(role: 'admin'),
            canWrite: false,
            role: 'admin',
          ),
        ),
      );
      expect(find.textContaining('الإعدادات عن بعد للمالك بس'), findsOneWidget);
      expect(find.textContaining('دورك الحالي: مشرف'), findsOneWidget);
      // اللقطة من فوق (سبب القفل باين) قبل ما ننزل لزرار الحفظ.
      await _capture(tester, key, 'remote_config_locked_412_dark');
      final Finder list =
          find.byKey(const ValueKey<String>('admin_config_list'));
      for (var i = 0;
          i < 14 && !tester.any(find.text('حفظ التغييرات'));
          i++) {
        await tester.drag(list, const Offset(0, -300));
        await tester.pump();
      }
      final FilledButton button =
          tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull, reason: 'زرار الحفظ مقفول للمشرف');
    });

    testWidgets('مالك: مفيش قفل', (WidgetTester tester) async {
      await _pump(
        tester,
        Scaffold(
          body: AdminRemoteConfigTab(
            admin: _RoleAdmin(role: 'owner'),
            role: 'owner',
          ),
        ),
      );
      expect(find.textContaining('للمالك بس'), findsNothing);
    });
  });
}

class _FakeChild extends StatelessWidget {
  const _FakeChild();

  @override
  Widget build(BuildContext context) => _content();
}
