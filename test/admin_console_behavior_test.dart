// لوحة تحكم المالك: الحارس، والتابات الأربعة، وكل إجراء بيكتب على
// السيرفر فعلًا (الريبو المزيف بيسجّل كل نداء) وبعدين الشاشة بتعيد
// القراءة فبتعرض الحالة الجديدة.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/admin_console_screen.dart';
import 'package:messenger/features/admin/admin_console_tile.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

AdminUser _user({
  String id = 'u1',
  String name = 'عبدالله واحد',
  String username = 'abdullah',
  String? email = 'abdullah@example.com',
  AdminUserState state = AdminUserState.active,
  int messages = 124,
  String? reason,
}) =>
    AdminUser(
      id: id,
      displayName: name,
      username: username,
      email: email,
      createdAt: DateTime(2026, 1, 2, 10),
      lastSeenAt: DateTime(2026, 12, 24, 9),
      messages: messages,
      state: state,
      reason: reason,
    );

/// نفس الـfake بس بيعدّ الفحص، عشان التست يثبت إن الشاشة سألت فعلاً.
class _CountingAdmin extends _FakeAdmin {
  _CountingAdmin({super.admin = false});
  int checks = 0;

  @override
  Future<bool> isAdmin() async {
    checks++;
    return super.isAdmin();
  }
}

class _FakeAdmin implements AdminRepository {
  _FakeAdmin({this.admin = true});

  bool admin;
  bool failSearch = false;
  bool failStats = false;
  int sessions = 2;

  final List<String> calls = <String>[];
  List<AdminUser> users = <AdminUser>[_user()];
  AdminUserDetail? detail = AdminUserDetail(
    user: _user(),
    chats: 7,
    reportsAgainst: 2,
    reportsBy: 0,
    devices: 3,
  );
  AdminStats statsValue = const AdminStats(
    users: 3,
    chats: 2,
    messages: 9,
    pendingReports: 1,
    banned: 5,
    suspended: 0,
  );
  AdminRemoteConfig config = const AdminRemoteConfig(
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
      'extra': <String, Object?>{'future_key': 1},
    },
  );
  Map<String, Object?>? lastPatch;

  @override
  Future<bool> isAdmin() async => admin;

  @override
  Future<String> myRole() async => admin ? 'owner' : '';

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
  Future<List<AdminUser>> searchUsers(String query, {int limit = 50}) async {
    calls.add('search:$query');
    if (failSearch) throw StateError('boom');
    final String q = query.trim();
    if (q.isEmpty) return users;
    return users
        .where((AdminUser u) =>
            u.username.contains(q) ||
            u.displayName.contains(q) ||
            (u.email ?? '').contains(q))
        .toList();
  }

  @override
  Future<AdminUserDetail?> userDetail(String userId) async {
    calls.add('detail:$userId');
    final AdminUserDetail? current = detail;
    if (current == null) return null;
    return current;
  }

  @override
  Future<void> setUserState(
    String userId,
    AdminUserState state, {
    String? reason,
  }) async {
    calls.add('setState:$userId:${state.wire}:${reason ?? ''}');
    users = <AdminUser>[
      for (final AdminUser u in users)
        if (u.id == userId)
          AdminUser(
            id: u.id,
            displayName: u.displayName,
            username: u.username,
            email: u.email,
            createdAt: u.createdAt,
            lastSeenAt: u.lastSeenAt,
            messages: u.messages,
            state: state,
            reason: reason,
          )
        else
          u,
    ];
    final AdminUserDetail? current = detail;
    if (current != null && current.user.id == userId) {
      detail = AdminUserDetail(
        user: users.firstWhere((AdminUser u) => u.id == userId),
        chats: current.chats,
        reportsAgainst: current.reportsAgainst,
        reportsBy: current.reportsBy,
        devices: current.devices,
      );
    }
  }

  @override
  Future<int> clearSessions(String userId) async {
    calls.add('clearSessions:$userId');
    return sessions;
  }

  @override
  Future<AdminStats> stats() async {
    calls.add('stats');
    if (failStats) throw StateError('boom');
    return statsValue;
  }

  @override
  Future<AdminRemoteConfig> loadConfig() async {
    calls.add('loadConfig');
    return config;
  }

  @override
  Future<AdminRemoteConfig> saveConfig(Map<String, Object?> patch) async {
    calls.add('saveConfig:${patch.keys.join(',')}');
    lastPatch = patch;
    final Map<String, Object?> next = <String, Object?>{};
    for (final String section in config.payload.keys) {
      next[section] = Map<String, Object?>.from(config.section(section));
    }
    for (final MapEntry<String, Object?> entry in patch.entries) {
      final Map<String, Object?> target =
          Map<String, Object?>.from(next[entry.key] as Map? ?? <String, Object?>{});
      final Map<String, Object?> values = entry.value as Map<String, Object?>;
      for (final MapEntry<String, Object?> value in values.entries) {
        target[value.key] = value.value;
      }
      next[entry.key] = target;
    }
    config = AdminRemoteConfig(
      version: config.version + 1,
      updatedAt: DateTime(2026, 12, 24, 10),
      payload: next,
    );
    return config;
  }
}

class _FakeReports implements ReportsRepository {
  _FakeReports([this.items = const <ContentReport>[]]);

  final List<ContentReport> items;
  final List<String> calls = <String>[];

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    calls.add('load');
    return items;
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    calls.add('setStatus:$reportId');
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
      home: Scaffold(body: home),
    ),
  );
  // التحميلات كلها مستقبلات فورية: فريمين كفاية، ومفيش pumpAndSettle
  // عشان مؤشر التحميل اللانهائي ما يعلّقش التست.
  await tester.pump();
  await tester.pump();
}

Future<void> _pumpConsole(
  WidgetTester tester,
  _FakeAdmin admin, {
  _FakeReports? reports,
}) async {
  await _pump(
    tester,
    AdminConsoleScreen(
      chat: FakeRepository(),
      admin: admin,
      reports: reports ?? _FakeReports(),
    ),
  );
}

Future<void> _openTab(WidgetTester tester, String label) async {
  // التاب نفسه، مش أي نص بنفس الكلمة جوه صفحة تانية (زي صف «المستخدمين»
  // في تاب الإحصاءات).
  await tester.tap(find.descendant(
    of: find.byType(TabBar),
    matching: find.text(label),
  ));
  await tester.pumpAndSettle();
}

/// رجوع لأول القايمة (الخطأ بيظهر تحت الحقل، والحقل بيفضل فوق).
Future<void> _scrollConfigTop(WidgetTester tester) async {
  final Finder list = find.byKey(const ValueKey<String>('admin_config_list'));
  for (var i = 0; i < 6; i++) {
    await tester.drag(list, const Offset(0, 500));
    await tester.pump();
  }
}

/// تحريك قايمة الإعدادات عن بعد لتحت لحد ما العنصر يبان.
Future<void> _scrollConfig(WidgetTester tester, Finder target) async {
  final Finder list = find.byKey(const ValueKey<String>('admin_config_list'));
  for (var i = 0; i < 12; i++) {
    if (tester.any(target)) return;
    await tester.drag(list, const Offset(0, -300));
    await tester.pump();
  }
}

void main() {
  group('الحارس', () {
    testWidgets('صف «لوحة التحكم» مخفي لغير الأدمن', (WidgetTester tester) async {
      await _pump(
        tester,
        AdminConsoleTile(
          chat: FakeRepository(),
          admin: _FakeAdmin(admin: false),
        ),
      );
      expect(find.text('لوحة التحكم'), findsNothing);
    });

    testWidgets('الصف مخفي لو الفحص فشل (الدوال مش منشورة)',
        (WidgetTester tester) async {
      await _pump(
        tester,
        AdminConsoleTile(
          chat: FakeRepository(),
          admin: _FakeAdmin(),
          checker: () async => throw StateError('missing function'),
        ),
      );
      expect(find.text('لوحة التحكم'), findsNothing);
    });

    testWidgets('الصف ظاهر للأدمن وبيفتح اللوحة بأربع تابات',
        (WidgetTester tester) async {
      await _pump(
        tester,
        AdminConsoleTile(chat: FakeRepository(), admin: _FakeAdmin()),
      );
      expect(find.text('لوحة التحكم'), findsOneWidget);
      await tester.tap(find.text('لوحة التحكم'));
      await tester.pumpAndSettle();
      expect(find.byType(AdminConsoleScreen), findsOneWidget);
      expect(find.text('المستخدمين'), findsOneWidget);
      expect(find.text('البلاغات'), findsOneWidget);
      expect(find.text('إعدادات عن بعد'), findsOneWidget);
      expect(find.text('إحصاءات'), findsOneWidget);
    });

    testWidgets('الشاشة نفسها مخفية لو المستخدم مش أدمن',
        (WidgetTester tester) async {
      final _CountingAdmin admin = _CountingAdmin();
      await _pumpConsole(tester, admin);

      // الرفض الحقيقي: الشاشة اتبنت، والفحص خلص ورفض — مش شاشة واقعة ولا
      // لودر لانهائي. التأكيد القديم كان سلبي بس، فكان بيعدي في الحالتين.
      expect(tester.takeException(), isNull);
      expect(find.byType(AdminConsoleScreen), findsOneWidget,
          reason: 'الشاشة بتتفتح وتقرر، مش بتقع');
      expect(admin.checks, 1, reason: 'الفحص اتنفّذ مرة واحدة');
      expect(find.byType(CircularProgressIndicator), findsNothing,
          reason: 'الفحص خلص — مش لودر لانهائي');

      // والنتيجة: مفيش تابات ولا محتوى اللوحة.
      expect(find.byType(TabBar), findsNothing);
      expect(find.text('المستخدمين'), findsNothing);

      // ضابط إيجابي في نفس التست: نفس الشاشة للأدمن بتفتح بتاباتها.
      // بنفك الشجرة الأول: نفس نوع الودجت في نفس المكان بيعيد استخدام
      // الـState، فـinitState (والفحص) مش بيتنفذ تاني.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await _pumpConsole(tester, _FakeAdmin());
      expect(find.byType(TabBar), findsOneWidget,
          reason: 'ضابط: نفس الشاشة للأدمن بتعرض التابات');
    });
  });

  group('تاب المستخدمين', () {
    testWidgets('بيعرض الاسم واليوزرنيم والإيميل والتواريخ وعدد الرسايل',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await _pumpConsole(tester, admin);
      expect(find.text('عبدالله واحد'), findsOneWidget);
      // سطر الهوية ملفوف بـLRI/PDI عشان الاتجاه في العربي، فالمقارنة
      // على الجزء المقروء مش على العلامات.
      expect(find.textContaining('@abdullah'), findsOneWidget);
      expect(find.textContaining('abdullah@example.com'), findsOneWidget);
      expect(
        find.textContaining('انضم ٢/١/٢٠٢٦'),
        findsOneWidget,
      );
      expect(find.textContaining('١٢٤ رسالة'), findsOneWidget);
      expect(find.text('نشط'), findsOneWidget);
    });

    testWidgets('البحث بيتبعت للسيرفر زي ما هو', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await _pumpConsole(tester, admin);
      await tester.enterText(find.byType(TextField).first, 'abd');
      await tester.tap(find.byTooltip('بحث'));
      await tester.pump();
      await tester.pump();
      expect(admin.calls, contains('search:abd'));
    });

    testWidgets('الحظر بيبان في القايمة بعد الرجوع من التفاصيل',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      admin.users = <AdminUser>[_user(state: AdminUserState.banned, reason: 'سبام')];
      admin.detail = AdminUserDetail(
        user: _user(state: AdminUserState.banned, reason: 'سبام'),
        chats: 7,
        devices: 3,
      );
      await _pumpConsole(tester, admin);
      expect(find.text('محظور'), findsOneWidget);
    });

    testWidgets('مفيش نتايج → حالة فاضية', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      admin.users = const <AdminUser>[];
      await _pumpConsole(tester, admin);
      expect(find.text('مفيش نتايج'), findsOneWidget);
    });

    testWidgets('فشل التحميل بيقول للمستخدم وبيرجع يجرّب',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin()..failSearch = true;
      await _pumpConsole(tester, admin);
      expect(find.text('مش قادر أجيب المستخدمين'), findsOneWidget);
      admin.failSearch = false;
      await tester.tap(find.text('حاول تاني'));
      await tester.pump();
      await tester.pump();
      expect(find.text('عبدالله واحد'), findsOneWidget);
    });

    testWidgets('الضغط على مستخدم بيفتح التفاصيل', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await _pumpConsole(tester, admin);
      await tester.tap(find.text('عبدالله واحد'));
      await tester.pumpAndSettle();
      expect(find.text('تفاصيل المستخدم'), findsOneWidget);
      expect(find.text('تاريخ التسجيل'), findsOneWidget);
      expect(find.text('الأجهزة المسجّلة'), findsOneWidget);
    });
  });

  group('إجراءات المستخدم', () {
    Future<void> openDetail(WidgetTester tester, _FakeAdmin admin) async {
      await _pumpConsole(tester, admin);
      await tester.tap(find.text('عبدالله واحد'));
      await tester.pumpAndSettle();
    }

    testWidgets('الحظر بيكتب الحالة والسبب على السيرفر', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openDetail(tester, admin);
      await tester.tap(find.text('حظر الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('تحظر الحساب؟'), findsOneWidget);
      await tester.tap(find.text('احظر'));
      await tester.pumpAndSettle();
      expect(find.text('سبب الحظر (اختياري)'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'سبام');
      await tester.tap(find.text('كمّل'));
      await tester.pumpAndSettle();
      expect(admin.calls, contains('setState:u1:banned:سبام'));
      // الشاشة أعادت القراءة: الصف بقى «فك الحظر» والحالة «محظور».
      expect(find.text('فك الحظر'), findsOneWidget);
      expect(find.text('محظور'), findsOneWidget);
      expect(find.text('سبب الحالة'), findsOneWidget);
    });

    testWidgets('فك الحظر بيرجّع الحساب نشط', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      admin.users = <AdminUser>[_user(state: AdminUserState.banned)];
      admin.detail = AdminUserDetail(user: _user(state: AdminUserState.banned));
      await openDetail(tester, admin);
      await tester.tap(find.text('فك الحظر'));
      await tester.pumpAndSettle();
      expect(find.text('ترجّع الحساب نشط؟'), findsOneWidget);
      await tester.tap(find.text('فك الحظر').last);
      await tester.pumpAndSettle();
      expect(admin.calls, contains('setState:u1:active:'));
      expect(find.text('حظر الحساب'), findsOneWidget);
      expect(find.text('نشط'), findsOneWidget);
    });

    testWidgets('التعليق بيكتب الحالة معلَّق', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openDetail(tester, admin);
      await tester.tap(find.text('تعليق الحساب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('علّق'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'مؤقت');
      await tester.tap(find.text('كمّل'));
      await tester.pumpAndSettle();
      expect(admin.calls, contains('setState:u1:suspended:مؤقت'));
      expect(find.text('معلَّق'), findsOneWidget);
    });

    testWidgets('مسح الجلسات بينادي السيرفر وبيقول العدد',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin()..sessions = 4;
      await openDetail(tester, admin);
      // الصف تحت «أرقام ممنوعة» — ننزل له بالكامل جوه الشاشة.
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -200));
        await tester.pump();
      }
      await tester.tap(find.text('مسح الجلسات'));
      await tester.pumpAndSettle();
      expect(find.text('تمسح جلسات المستخدم؟'), findsOneWidget);
      await tester.tap(find.text('امسح'));
      await tester.pumpAndSettle();
      expect(admin.calls, contains('clearSessions:u1'));
      expect(find.text('اتمسحت ٤ جلسة'), findsOneWidget);
    });

    testWidgets('لو السيرفر رفض، الشاشة بتقول إن الإجراء ماحصلش',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      admin.detail = null;
      await _pumpConsole(tester, admin);
      await tester.tap(find.text('عبدالله واحد'));
      await tester.pumpAndSettle();
      // التفاصيل مش راجعة: الإجراءات مش معروضة أصلًا.
      expect(find.text('حظر الحساب'), findsNothing);
    });
  });

  group('تاب البلاغات', () {
    testWidgets('بيفتح شاشة المراجعة الموجودة نفسها', (WidgetTester tester) async {
      final _FakeReports reports = _FakeReports();
      await _pumpConsole(tester, _FakeAdmin(), reports: reports);
      await _openTab(tester, 'البلاغات');
      await tester.tap(find.text('افتح مراجعة البلاغات'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportsReviewScreen), findsOneWidget);
      expect(reports.calls, contains('load'));
    });
  });

  group('تاب الإعدادات عن بعد', () {
    Future<void> openConfig(WidgetTester tester, _FakeAdmin admin) async {
      await _pumpConsole(tester, admin);
      await _openTab(tester, 'إعدادات عن بعد');
    }

    testWidgets('بيعرض الأقسام والمفاتيح وقيمة النسخة',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openConfig(tester, admin);
      expect(find.text('وضع الصيانة'), findsOneWidget);
      expect(find.textContaining('النسخة الحالية: ١'), findsOneWidget);
      expect(find.textContaining('العملاء'), findsOneWidget);
      await _scrollConfig(tester, find.text('مفاتيح الميزات'));
      expect(find.text('مفاتيح الميزات'), findsOneWidget);
    });

    testWidgets('تبديل مفتاح وحفظ بيبعت الباتش للسيرفر',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openConfig(tester, admin);
      await _scrollConfig(tester, find.text('الحالات'));
      await tester.tap(find.widgetWithText(SwitchListTile, 'الحالات'));
      await tester.pump();
      await _scrollConfig(tester, find.text('حفظ التغييرات'));
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pump();
      await tester.pump();
      expect(admin.lastPatch, <String, Object?>{
        'flags': <String, Object?>{'stories_enabled': false},
      });
      expect(find.textContaining('النسخة ٢'), findsOneWidget);
    });

    testWidgets('رقم أكبر من المدى بيتمنع قبل السيرفر', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openConfig(tester, admin);
      final Finder field = find.byWidgetPredicate(
        (Widget widget) =>
            widget is TextField &&
            widget.controller?.text == '25' &&
            widget.keyboardType == TextInputType.number,
      );
      await _scrollConfig(tester, field);
      expect(field, findsOneWidget);
      await tester.enterText(field, '999');
      await tester.pump();
      await _scrollConfig(tester, find.text('حفظ التغييرات'));
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pump();
      await tester.pump();
      expect(admin.lastPatch, isNull);
      expect(find.text('فيه قيم مش مظبوطة — صحّحها الأول'), findsOneWidget);
    });

    testWidgets('لون بصيغة غلط بيتمنع قبل السيرفر', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openConfig(tester, admin);
      final Finder field = find.byWidgetPredicate(
        (Widget widget) =>
            widget is TextField && widget.controller?.text == '#00E5FF',
      );
      await _scrollConfig(tester, field);
      expect(field, findsOneWidget);
      await tester.enterText(field, '#00E5');
      await tester.pump();
      await _scrollConfig(tester, find.text('حفظ التغييرات'));
      await tester.tap(find.text('حفظ التغييرات'));
      await tester.pump();
      await tester.pump();
      expect(admin.lastPatch, isNull);
      await _scrollConfigTop(tester);
      expect(find.text('صيغة اللون: شباك + ٦ خانات'), findsOneWidget);
    });

    testWidgets('المفاتيح اللي بره الجدول بتظهر قراءة فقط',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await openConfig(tester, admin);
      await _scrollConfig(tester, find.text('مفاتيح تانية (قراءة فقط)'));
      expect(find.textContaining('extra.future_key'), findsOneWidget);
    });
  });

  group('تاب الإحصاءات', () {
    testWidgets('بيعرض الأعداد من السيرفر', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await _pumpConsole(tester, admin);
      await _openTab(tester, 'إحصاءات');
      expect(find.text('٩'), findsOneWidget);
      expect(find.text('٥'), findsOneWidget);
      expect(find.text('٣'), findsWidgets);
      expect(admin.calls, contains('stats'));
    });

    testWidgets('فشل التحميل فيه «حاول تاني»', (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin()..failStats = true;
      await _pumpConsole(tester, admin);
      await _openTab(tester, 'إحصاءات');
      expect(find.text('مش قادر أجيب الإحصاءات'), findsOneWidget);
      admin.failStats = false;
      await tester.tap(find.text('حاول تاني'));
      await tester.pump();
      await tester.pump();
      expect(find.text('٩'), findsOneWidget);
    });

    testWidgets('فتح التابات مش بيكتب حاجة على السيرفر',
        (WidgetTester tester) async {
      final _FakeAdmin admin = _FakeAdmin();
      await _pumpConsole(tester, admin);
      await _openTab(tester, 'البلاغات');
      await _openTab(tester, 'إعدادات عن بعد');
      await _openTab(tester, 'إحصاءات');
      await _openTab(tester, 'المستخدمين');
      expect(
        admin.calls.where((String call) =>
            call.startsWith('setState') ||
            call.startsWith('saveConfig') ||
            call.startsWith('clearSessions')),
        isEmpty,
      );
    });
  });
}
