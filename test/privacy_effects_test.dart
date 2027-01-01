import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_presence_channel.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/data/presence_status.dart';
import 'package:messenger/data/privacy_presence_cache.dart';
import 'package:messenger/data/supabase_chat_repository.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// تدقيق «الإعدادات والخصوصية»: كل مفتاح في شاشة الخصوصية له أثر مقاس.
///
/// مش «الويدجت موجود» — بنقيس اللي بيحصل بعد ما المفتاح يتغيّر: نص الهيدر،
/// قايمة المحادثات، النداء اللي بيوصل للسيرفر، أو بوابة السيرفر اللي بتتنفذ.
Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

PrivacySettings _settings({
  PrivacyScope lastSeen = PrivacyScope.everyone,
  PrivacyScope groupsAdd = PrivacyScope.everyone,
  bool hasGroupsAdd = true,
  int defaultDisappearingSeconds = 0,
  bool hasDefaultDisappearing = true,
  bool readReceipts = true,
}) =>
    PrivacySettings(
      lastSeen: lastSeen,
      groupsAdd: groupsAdd,
      hasGroupsAdd: hasGroupsAdd,
      defaultDisappearingSeconds: defaultDisappearingSeconds,
      hasDefaultDisappearing: hasDefaultDisappearing,
      profilePhoto: PrivacyScope.everyone,
      about: PrivacyScope.everyone,
      status: PrivacyScope.everyone,
      readReceipts: readReceipts,
      mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
    );

String _sql(String name) {
  final File file = File('supabase/$name');
  expect(file.existsSync(), isTrue, reason: 'ملف الـSQL موجود: $name');
  return file.readAsStringSync();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppSettingsStore.instance.load();
    PrivacyPresenceCache.instance.reset();
  });

  group('آخر ظهور', () {
    test('«محدش» بيقفل إعلان حضورنا في القناة', () {
      PrivacyPresenceCache.instance.updateFrom(_settings());
      expect(ChatPresenceChannel.presenceAnnounceAllowed(), isTrue);

      PrivacyPresenceCache.instance
          .updateFrom(_settings(lastSeen: PrivacyScope.nobody));
      expect(ChatPresenceChannel.presenceAnnounceAllowed(), isFalse,
          reason: '«محدش» = مفيش إعلان حضور ولا عرض حضور غيري');
    });

    test('«محدش» بيمشي لآخر الشات: الهيدر مابيعرضش آخر ظهور', () {
      PrivacyPresenceCache.instance
          .updateFrom(_settings(lastSeen: PrivacyScope.nobody));
      final PresenceStatus status = presenceStatusOf(
        DateTime.now().subtract(const Duration(minutes: 15)),
      );
      expect(status.known, isFalse);
      expect(status.label, isEmpty);
    });

    testWidgets('شات مفتوح بعد «محدش»: مفيش «متصل الآن» ولا «آخر ظهور»',
        (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      PrivacyPresenceCache.instance
          .updateFrom(_settings(lastSeen: PrivacyScope.nobody));
      final ChatSummary chat = directChat();
      final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);
      repo.lastSeen['friend'] = DateTime.now();

      await tester.pumpWidget(_app(
        ChatScreen(repository: repo, me: repo.me, chat: chat),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();

      expect(find.textContaining('متصل الآن'), findsNothing);
      expect(find.textContaining('آخر ظهور'), findsNothing);
    });
  });

  group('الحظر وفك الحظر', () {
    testWidgets('المحظور بتختفي محادثته من القايمة، وبترجع بعد فك الحظر',
        (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final ChatSummary chat = directChat();
      final FakeRepository repo = FakeRepository(chats: <ChatSummary>[chat]);

      Future<void> openList() async {
        // شجرة جديدة كل مرة عشان الشاشة تعيد تحميل المحظورين من الريبو.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(_app(
          ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
        ));
        await tester.pumpAndSettle();
      }

      await openList();
      expect(find.text('آخر رسالة'), findsWidgets,
          reason: 'قبل الحظر المحادثة ظاهرة');

      repo.blocked.add('friend');
      await openList();
      expect(find.text('آخر رسالة'), findsNothing,
          reason: 'محادثة المحظور مش بتظهر في القايمة');

      repo.blocked.clear();
      await openList();
      expect(find.text('آخر رسالة'), findsWidgets,
          reason: 'بعد فك الحظر المحادثة رجعت');
    });
  });

  group('علامات القراءة', () {
    testWidgets('إطفاء القراءة بيوصل للسيرفر كـ read_receipts=false',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('علامات القراءة'));
      await tester.pumpAndSettle();

      expect(repo.savedPrivacyFields, contains('read_receipts'),
          reason: 'الحفظ بيروح للسيرفر بالحقل ده');
      expect(repo.privacy.readReceipts, isFalse);
      // الإعدادين مستقلين (قرار منتج): إطفاء القراءة مابيقفلش آخر ظهور.
      // الشاشة بتقول ده صريح في شرح الصف («آخر ظهور ليك إعداد لوحده») وفيه
      // صف منفصل لآخر ظهور — التست القديم كان بيثبت ربط مش موجود.
      expect(repo.privacy.lastSeen, PrivacyScope.everyone,
          reason: 'إطفاء القراءة مابيغيّرش آخر ظهور');
    });

    test('بوابة السيرفر موجودة: mark_read مابيحدّثش last_read_seq', () {
      final String sql = _sql('patch_063b_receipts_gate.sql');
      expect(sql.contains('read_receipts'), isTrue);
      expect(sql.contains('last_read_seq'), isTrue,
          reason: 'الدالة بتمنع تحديث القراءة لما الإعداد مقفول');
    });
  });

  group('الرسائل المختفية الافتراضية', () {
    testWidgets('اختيار ٧ أيام بيتبعت للسيرفر كـ 604800', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسائل المختفية الافتراضية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٧ أيام').last);
      await tester.pumpAndSettle();

      expect(repo.privacy.defaultDisappearingSeconds, 604800);
      expect(repo.savedPrivacyFields, contains('default_disappearing_seconds'));
    });

    test('السيرفر بيطبّق الافتراضي وقت إنشاء المحادثة', () {
      final String sql = _sql('patch_132_default_disappearing.sql');
      // تريجر على الإدخال في chats — مش على الواجهة.
      expect(sql.contains('function public.tg_chat_default_disappearing'),
          isTrue);
      expect(
          RegExp(r'create trigger chats_default_disappearing[\s\S]*?before insert on public\.chats')
              .hasMatch(sql),
          isTrue,
          reason: 'التريجر لازم يكون before insert على chats');
      expect(sql.contains('where ps.user_id = new.created_by'), isTrue,
          reason: 'الافتراضي بيتقرا من صاحب المحادثة');
      // المسارين اللي بيعملوا محادثة جديدة لازم يسيحوا العمود فاضي،
      // وإلا التريجر مش هيلاقي 0 ومش هيطبّق الافتراضي.
      final String schema = _sql('000a_schema.sql');
      for (final String fn in <String>[
        'create_direct_chat',
        'create_group_chat'
      ]) {
        final RegExpMatch? m = RegExp(
                r'function public\.' + fn + r'\([\s\S]*?\$\$;')
            .firstMatch(schema);
        expect(m, isNotNull, reason: 'الدالة $fn موجودة');
        final String body = m!.group(0)!;
        final int insertAt = body.indexOf('insert into public.chats');
        expect(insertAt, greaterThan(-1), reason: '$fn بتعمل صف في chats');
        final String insert = body.substring(insertAt);
        expect(insert.contains('disappearing_seconds'), isFalse,
            reason: '$fn مش بتبعت disappearing_seconds — الافتراضي بيتطبق');
      }
    });

    test('غياب العمود = hasDefaultDisappearing false (الصف يتخفي)', () {
      final PrivacySettings old = PrivacySettings.fromMap(<String, dynamic>{
        'last_seen': 'everyone',
        'groups_add': 'everyone',
      });
      expect(old.hasDefaultDisappearing, isFalse);
      expect(old.defaultDisappearingSeconds, 0);
      expect(
          old.copyWith(defaultDisappearingSeconds: 604800).hasDefaultDisappearing,
          isFalse);
      // والعمود لما يرجع في الرد العلم بيبقى true.
      final PrivacySettings fresh = PrivacySettings.fromMap(<String, dynamic>{
        'default_disappearing_seconds': 604800,
      });
      expect(fresh.hasDefaultDisappearing, isTrue);
      expect(fresh.defaultDisappearingSeconds, 604800);
    });

    testWidgets('من غير عمود المدة الافتراضية الصف مخفي', (tester) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings(hasDefaultDisappearing: false);
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.text('الرسائل المختفية الافتراضية'), findsNothing);
    });

    testWidgets('من غير عمود groups_add الصف بتاعه مخفي والتاني ظاهر',
        (tester) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings(hasGroupsAdd: false, hasDefaultDisappearing: true);
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.text('مين يقدر يضيفني للمجموعات'), findsNothing);
      expect(find.text('الرسائل المختفية الافتراضية'), findsOneWidget);
    });

    testWidgets('تغيير المدة الافتراضية مابيلمسش المحادثات الموجودة',
        (tester) async {
      // واتساب: الافتراضي بيتطبق على المحادثات الجديدة بس. لو الشاشة نادت
      // setChatDisappearing على محادثة موجودة، ده كسر للقاعدة.
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الرسائل المختفية الافتراضية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('٧ أيام').last);
      await tester.pumpAndSettle();

      expect(repo.savedPrivacyFields, contains('default_disappearing_seconds'));
      expect(repo.savedPrivacyFields, hasLength(1),
          reason: 'الحفظ بيخص عمود الإعداد الافتراضي بس');
      expect(
          repo.calls.where((String c) => c.startsWith('setChatDisappearing')),
          isEmpty,
          reason: 'مفيش أي محادثة موجودة اتغيّر إعدادها');
    });

    test('السيرفر بيطبّق الافتراضي على الإنشاء بس — مفيش أي كتابة على الموجود',
        () {
      // مكان واحد بس في الـSQL كله بيقرا `default_disappearing_seconds`:
      // تريجر الإدخال (patch_132) + منح الصلاحية (patch_138).
      final List<String> readers = <String>[];
      for (final FileSystemEntity f
          in Directory('supabase').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.sql')) continue;
        if (f.readAsStringSync().contains('default_disappearing_seconds')) {
          readers.add(f.uri.pathSegments.last);
        }
      }
      readers.sort();
      // `patch_190` بيذكره في سطر توثيق (سجل الهجرات)، و`patch_195` بيقراه
      // في دالة قراءة إعدادات — الاتنين مش بيكتبوا على محادثات موجودة.
      // القايمة بتكبر بالاسم مع سبب، مش بتتوسّع لماتشر عام.
      expect(
          readers,
          <String>[
            'patch_132_default_disappearing.sql',
            'patch_132_default_disappearing_ROLLBACK.sql',
            'patch_138_privacy_default_disappearing_grant.sql',
            'patch_138_privacy_default_disappearing_grant_ROLLBACK.sql',
            'patch_190_schema_migrations.sql',
            'patch_195_live_functions_boot.sql',
          ],
          reason: 'أي ملف تاني بيلمس الافتراضي = احتمال تطبيقه على محادثات موجودة');

      // الملفين الجداد مالهمش أي كتابة على المحادثات: 190 توثيق و195 قراءة.
      for (final String extra in <String>[
        'patch_190_schema_migrations.sql',
        'patch_195_live_functions_boot.sql',
      ]) {
        final String body = _sql(extra).toLowerCase();
        expect(body.contains('update public.chats'), isFalse,
            reason: '$extra بيكتب على المحادثات — الافتراضي هيتطبق على الموجود');
      }

      final String sql = _sql('patch_132_default_disappearing.sql');
      // تريجر الإدخال بس: مفيش update ولا after update.
      expect(sql.contains('update public.chats'), isFalse,
          reason: 'الافتراضي مايتكتبش على صفوف موجودة');
      expect(sql.contains('after update'), isFalse);
      expect(sql.contains('after insert'), isFalse);
    });

    test('خيارات الشاشة = قيم قيد السيرفر بالحرف', () {
      final String sql = _sql('patch_132_default_disappearing.sql');
      final RegExpMatch? m = RegExp(
              r'check \(default_disappearing_seconds in \(([^)]*)\)\)')
          .firstMatch(sql);
      expect(m, isNotNull, reason: 'قيد القيم موجود');
      final Set<int> server = m!
          .group(1)!
          .split(',')
          .map((String v) => int.parse(v.trim()))
          .toSet();
      expect(kDefaultDisappearingChoices.keys.toSet(), server,
          reason: 'أي قيمة في الشاشة مش موجودة على السيرفر = حفظ بيفشل');
    });
  });

  group('صلاحيات الحفظ على privacy_settings', () {
    /// كل مفتاح في toMap بيتكتب بالسيرفر، فلازم يكون له UPDATE grant على
    /// مستوى العمود — الجدول اتعمله `revoke all` والصلاحيات بالعمود بس.
    /// العمود الجديد مش بيورث صلاحية، وده اللي ضيّع «المدة الافتراضية»:
    /// الصف كان بيبان والحفظ بيرجع permission denied.
    test('كل عمود بيكتبه التطبيق له grant update', () {
      final Set<String> granted = <String>{};
      final RegExp grant = RegExp(
          r'grant update\s*\(([^)]*)\)\s*on public\.privacy_settings',
          caseSensitive: false);
      for (final FileSystemEntity f
          in Directory('supabase').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.sql')) continue;
        for (final RegExpMatch m in grant.allMatches(f.readAsStringSync())) {
          granted.addAll(m
              .group(1)!
              .split(',')
              .map((String c) => c.trim().toLowerCase()));
        }
      }
      final List<String> written =
          const PrivacySettings().toMap().keys.toList();
      final List<String> missing =
          written.where((String k) => !granted.contains(k)).toList();
      expect(missing, isEmpty,
          reason: 'أعمدة بيكتبها التطبيق ومفيش عليها grant update: $missing');
    });
  });

  group('مؤشر الكتابة', () {
    testWidgets('السويتش بيقفل إشارة «بيكتب…» فعلًا', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      expect(SupabaseChatRepository.typingBroadcastAllowed(), isTrue);
      await tester.tap(find.text('مؤشر «بيكتب…»'));
      await tester.pumpAndSettle();

      expect(AppSettingsStore.instance.typingBroadcast.value, isFalse);
      expect(SupabaseChatRepository.typingBroadcastAllowed(), isFalse,
          reason: 'الإشارة مش بتتبعت لما المفتاح مقفول');
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(AppSettingsStore.keyTypingBroadcast), isFalse);
    });
  });

  group('الصورة والنبذة والحالة', () {
    testWidgets('تغيير الصورة بيتبعت للسيرفر كـ profile_photo', (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الصورة الشخصية'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('محدش').last);
      await tester.pumpAndSettle();

      expect(repo.privacy.profilePhoto, PrivacyScope.nobody);
      expect(repo.savedPrivacyFields, contains('profile_photo'));
    });

    test('السيرفر بيفلتر الأربعة بنفس الدالة', () {
      final String sql = _sql('patch_060_privacy_settings.sql');
      expect(sql.contains('can_see_profile_field'), isTrue);
      for (final String field in <String>[
        'last_seen',
        'profile_photo',
        'about',
        'status',
      ]) {
        expect(sql.contains("'$field'"), isTrue,
            reason: 'الحقل «$field» داخل بوابة can_see_profile_field');
      }
    });
  });

  group('مين يقدر يضيفني للمجموعات', () {
    test('الافتراضي «الكل» — السلوك القديم مايتغيّرش', () {
      const PrivacySettings settings = PrivacySettings();
      expect(settings.groupsAdd, PrivacyScope.everyone);
      expect(settings.toMap()['groups_add'], 'everyone');
      final PrivacySettings back = PrivacySettings.fromMap(settings.toMap());
      expect(back.groupsAdd, PrivacyScope.everyone);
      expect(back.hasGroupsAdd, isTrue);
    });

    test('غياب العمود = hasGroupsAdd false (الصف يتخفي)', () {
      final PrivacySettings old = PrivacySettings.fromMap(<String, dynamic>{
        'last_seen': 'contacts',
        'read_receipts': true,
      });
      expect(old.hasGroupsAdd, isFalse);
      expect(old.groupsAdd, PrivacyScope.everyone);
      // copyWith بيحافظ على العلم — الحفظ الجزئي مش بيرجّع الصف يظهر بالغلط.
      expect(old.copyWith(groupsAdd: PrivacyScope.nobody).hasGroupsAdd, isFalse);
    });

    testWidgets('من غير عمود groups_add الصف مخفي', (tester) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings(hasGroupsAdd: false);
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();
      expect(find.text('مين يقدر يضيفني للمجموعات'), findsNothing);
    });

    testWidgets('اختيار «محدش» بيتحفظ على السيرفر كـ groups_add=nobody',
        (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final FakeRepository repo = FakeRepository();
      repo.privacy = _settings();
      await tester.pumpWidget(_app(PrivacySettingsScreen(repository: repo)));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
          find.text('مين يقدر يضيفني للمجموعات'), 200,
          scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('مين يقدر يضيفني للمجموعات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('محدش').last);
      await tester.pumpAndSettle();

      expect(repo.privacy.groupsAdd, PrivacyScope.nobody);
      expect(repo.savedPrivacyFields, contains('groups_add'));
    });

    test('السيرفر بيمنع/يسمح من نفس الدالة في المكانين', () {
      final String sql = _sql('patch_135_privacy_groups_add.sql');
      // العمود والقيد والافتراضي
      expect(sql.contains("add column if not exists groups_add"), isTrue);
      expect(sql.contains("default 'everyone'"), isTrue);
      expect(sql.contains("check (groups_add in ('everyone', 'contacts', 'nobody'))"),
          isTrue);
      // دالة القرار وبالفروع التلاتة
      expect(sql.contains('function public.can_add_to_group'), isTrue);
      expect(sql.contains("when 'everyone' then true"), isTrue);
      expect(sql.contains("when 'contacts' then exists"), isTrue);
      expect(sql.contains('else false'), isTrue);
      // المكانين اللي بيضيفوا أعضاء لازم يمروا عليها
      final int gates = 'can_add_to_group('.allMatches(sql).length;
      expect(gates, greaterThanOrEqualTo(3),
          reason: 'التعريف + add_chat_member + create_group_chat');
      expect(sql.contains('function public.add_chat_member'), isTrue);
      expect(sql.contains('function public.create_group_chat'), isTrue);
    });
  });
}
