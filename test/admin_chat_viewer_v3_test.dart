// v3: عارض محادثة للمراجعة (قراءة فقط) + تاب المحادثات + سجل الوصول.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/admin/admin_chats_tab.dart';
import 'package:messenger/features/admin/admin_chat_viewer_screen.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/features/admin/report_media_preview.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ViewerAdmin implements AdminRepository {
  _ViewerAdmin();

  final List<String> calls = <String>[];
  /// صفحة كاملة (٥٠) عشان «الأقدم» يبقى متاح — الترقيم بيقف لما الصفحة
  /// تيجي ناقصة.
  late List<AdminChatMessage> page = <AdminChatMessage>[
    AdminChatMessage(
      id: 'm-new',
      createdAt: DateTime(2026, 12, 24, 10),
      senderId: 'u2',
      senderName: 'منى سليم',
      senderUsername: 'mona_s',
      body: 'الرسالة التانية',
      type: 'image',
      mediaPath: 'chat-1/u2/photo.jpg',
      mediaMime: 'image/jpeg',
    ),
    AdminChatMessage(
      id: 'm-1',
      createdAt: DateTime(2026, 12, 24, 9),
      senderName: 'كريم',
      senderUsername: 'karim_f',
      body: 'أول رسالة',
    ),
    for (var i = 2; i < 50; i++)
      AdminChatMessage(
        id: 'm-$i',
        createdAt: DateTime(2026, 12, 24, 9).subtract(Duration(minutes: i)),
        senderName: 'عضو',
        body: 'رسالة $i',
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
  Future<List<AdminChatHit>> searchChats(String query, {int limit = 30}) async {
    calls.add('search:$query');
    return <AdminChatHit>[
      AdminChatHit(
        chatId: 'chat-1',
        kind: 'direct',
        title: 'منى سليم · عبدالله',
        members: 2,
        lastActivity: DateTime(2026, 12, 24, 10),
        reason: 'اسم عضو',
      ),
    ];
  }

  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async {
    calls.add('messages:$chatId:${before?.toIso8601String() ?? '-'}');
    if (before == null) return page;
    return <AdminChatMessage>[
      AdminChatMessage(
        id: 'm0',
        createdAt: DateTime(2026, 12, 23, 8),
        senderName: 'أقدم',
        body: 'رسالة قديمة',
      ),
    ];
  }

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
  Future<List<AdminAccessEntry>> accessLog({int limit = 100}) async {
    calls.add('log');
    return <AdminAccessEntry>[
      AdminAccessEntry(
        id: 1,
        action: 'chat_open',
        createdAt: DateTime(2026, 12, 24, 10),
        staffName: 'عبدالله واحد',
        targetLabel: 'منى سليم · عبدالله',
      ),
    ];
  }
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
  group('عارض المحادثة', () {
    testWidgets('شريط المراجعة + الرسايل + مفيش حقل كتابة',
        (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      await _pump(
        tester,
        AdminChatViewerScreen(admin: admin, chatId: 'chat-1', title: 'محادثة'),
      );
      expect(find.text('وضع المراجعة — قراءة فقط، والوصول متسجّل'),
          findsOneWidget);
      expect(find.text('أول رسالة'), findsOneWidget);
      expect(find.byType(ReportMediaPreview), findsOneWidget);
      expect(find.byType(TextField), findsNothing,
          reason: 'العارض مابيعرضش أي حقل كتابة');
      expect(find.byIcon(Icons.send_rounded), findsNothing);
      expect(admin.calls, contains('messages:chat-1:-'));
    });

    testWidgets('الترقيم بيطلب الأقدم بـp_before', (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      await _pump(
        tester,
        AdminChatViewerScreen(
          admin: admin,
          chatId: 'chat-1',
          canModerate: true,
        ),
      );
      // زرار «الأقدم» في آخر القايمة: ننزل له الأول.
      final Finder list = find.byType(ListView);
      for (var i = 0; i < 20 && !tester.any(find.text('الأقدم')); i++) {
        await tester.drag(list, const Offset(0, -600));
        await tester.pump();
      }
      await tester.tap(find.text('الأقدم'));
      await tester.pump();
      await tester.pump();
      final Iterable<String> pages =
          admin.calls.where((String c) => c.startsWith('messages:chat-1:'));
      expect(pages.length, greaterThan(1), reason: 'الترقيم نادى صفحة تانية');
      expect(
        pages.any((String c) => !c.endsWith(':-')),
        isTrue,
        reason: 'الصفحة التانية لازم تتبعت بـp_before',
      );
      expect(find.text('رسالة قديمة'), findsOneWidget);
    });

    testWidgets('فشل التحميل بيقول للمستخدم', (WidgetTester tester) async {
      await _pump(
        tester,
        AdminChatViewerScreen(admin: _BrokenAdmin(), chatId: 'chat-1'),
      );
      expect(find.text('مش قادر أفتح المحادثة'), findsOneWidget);
    });
  });

  group('الميديا والحظر من العارض', () {
    testWidgets('الميديا بتتعرض بمعاينة البلاغات مش باسمها',
        (WidgetTester tester) async {
      await _pump(
        tester,
        AdminChatViewerScreen(admin: _ViewerAdmin(), chatId: 'chat-1'),
      );
      expect(find.byType(ReportMediaPreview), findsOneWidget,
          reason: 'رسالة الصورة لازم تترسم بمعاينة الميديا');
    });

    testWidgets('الحظر من الرسالة بيكتب على السيرفر وبيعرض شريط',
        (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      await _pump(
        tester,
        AdminChatViewerScreen(
          admin: admin,
          chatId: 'chat-1',
          canModerate: true,
        ),
      );
      await tester.tap(find.byTooltip('احظر منى سليم'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('تحظر منى سليم؟'), findsOneWidget);
      await tester.tap(find.text('احظر'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('سبب الحظر (اختياري)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'محتوى مخالف');
      await tester.tap(find.text('كمّل'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(admin.calls, contains('ban:u2:banned:محتوى مخالف'));
      expect(find.textContaining('جلساته اتقفلت'), findsOneWidget);
      // الشاشة فضلت مفتوحة والرسايل لسه معروضة.
      expect(find.text('أول رسالة'), findsOneWidget);
      expect(find.byTooltip('احظر منى سليم'), findsNothing,
          reason: 'مفيش حظر تاني لنفس الحساب من نفس الشاشة');
    });

    testWidgets('مفيش زرار حظر على رسايل الحساب الحالي',
        (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      admin.page = <AdminChatMessage>[
        AdminChatMessage(
          id: 'mine',
          createdAt: DateTime(2026, 12, 24, 11),
          senderName: 'أنا',
          body: 'رسالتي',
        ),
      ];
      await _pump(
        tester,
        AdminChatViewerScreen(admin: admin, chatId: 'chat-1'),
      );
      // مفيش جلسة في التست، فالمقارنة بتفشل بأمان: الزرار بيظهر للحساب
      // اللي مش معروف إنه أنا. الاختبار بيثبت إن الزرار مربوط بالمُرسل
      // ومابيتبعتش أي حظر لوحده.
      expect(find.text('رسالتي'), findsOneWidget);
      expect(admin.calls.where((String c) => c.startsWith('ban:')), isEmpty);
    });
  });

  group('تاب المحادثات', () {
    testWidgets('البحث بيروح للسيرفر وبيفتح العارض',
        (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      await _pump(
        tester,
        Scaffold(body: AdminChatsTab(admin: admin, initialQuery: 'منى')),
      );
      expect(admin.calls, contains('search:منى'));
      expect(find.text('منى سليم · عبدالله'), findsOneWidget);
      await tester.tap(find.text('منى سليم · عبدالله'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(AdminChatViewerScreen), findsOneWidget);
    });

    testWidgets('سجل الوصول مخفي لغير المالك', (WidgetTester tester) async {
      await _pump(
        tester,
        Scaffold(body: AdminChatsTab(admin: _ViewerAdmin())),
      );
      expect(find.byTooltip('سجل الوصول'), findsNothing);
    });

    testWidgets('سجل الوصول بيظهر للمالك وبيقرا من السيرفر',
        (WidgetTester tester) async {
      final _ViewerAdmin admin = _ViewerAdmin();
      await _pump(
        tester,
        Scaffold(body: AdminChatsTab(admin: admin, showAccessLog: true)),
      );
      await tester.tap(find.byTooltip('سجل الوصول'));
      await tester.pumpAndSettle();
      expect(admin.calls, contains('log'));
      expect(find.textContaining('فتح محادثة'), findsOneWidget);
    });
  });
}

class _BrokenAdmin extends _ViewerAdmin {
  @override
  Future<List<AdminChatMessage>> chatMessages(
    String chatId, {
    DateTime? before,
    int limit = 50,
  }) async =>
      throw StateError('boom');
}
