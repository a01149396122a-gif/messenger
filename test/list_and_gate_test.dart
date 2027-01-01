import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_config_service.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/design/widgets/rs_list_tile.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/data/update_notice.dart';
import 'package:messenger/data/update_prefs.dart';
import 'package:messenger/features/update/update_gate.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // مستخدم عادي مش أول فتح: حوار إعفاء البطارية (مرة واحدة في عمر
    // التسطيب) ما بيفتحش فوق القايمة ويقفل اللمس.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'battery_exemption_prompt_v1': true,
    });
  });

  testWidgets('قايمة المحادثات بتعرض المحادثة وبحثها يفلتر', (tester) async {
    final repo =
        FakeRepository(chats: [savedChatSummary(), directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    expect(find.text('الشلة'), findsAtLeastNWidgets(1));

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'الشلة');
    await tester.pumpAndSettle();

    expect(find.widgetWithText(RsListTile, 'الشلة'), findsOneWidget);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a message signal refreshes one row, reconnect refreshes the list', (tester) async {
    final changes = StreamController<Map<String, dynamic>>.broadcast();
    final reconnects = StreamController<String>.broadcast();
    final rows = [groupChat(), savedChatSummary()];
    final repo = FakeRepository(chats: rows);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      messageChanges: changes.stream,
      reconnections: reconnects.stream,
    )));
    await tester.pumpAndSettle();
    // القايمة بتجيب الصفحة الأولى، وبعدها بتكمّل لوحدها لحد ما الشاشة
    // تتملى (offset = عدد اللي اتحمّل)، فعدد النداءات في الفتح مش رقم ثابت.
    // بناخد اللي حصل كأساس ونقيس عليه.
    final int initial =
        repo.calls.where((call) => call.startsWith('loadChats:')).length;
    expect(initial, greaterThanOrEqualTo(1));
    // شبكة الأمان بتحاول تحديث القايمة كل ٢٠ ثانية (مقصودة: لو البث سكت)،
    // فبعد ٢١ ثانية لازم يكون فيه تحديث زيادة. التست القديم كان بيقول
    // «مفيش تحديث» — ده كان قبل شبكة الأمان.
    await tester.pump(const Duration(seconds: 21));
    final int afterIdle =
        repo.calls.where((call) => call.startsWith('loadChats:')).length;
    expect(afterIdle, initial,
        reason: 'الفتح جاب $initial نداء، وبعد ٢١ ثانية بقوا $afterIdle — '
            'فيه تحديث دوري مش متوقع');
    final before = rows.first;
    rows[0] = ChatSummary(
      id: before.id,
      type: before.type,
      title: before.title,
      members: before.members,
      myRole: before.myRole,
      seq: 3,
      lastMessageAt: DateTime.now(),
      lastMessageText: 'رسالة وصلت دلوقتي',
    );
    changes.add({'chat_id': before.id, 'seq': 3});
    changes.add({'chat_id': before.id, 'seq': 3});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(repo.calls.where((call) => call == 'loadChat:${before.id}'), hasLength(1));
    expect(find.textContaining('رسالة وصلت دلوقتي'), findsOneWidget);
    // إعادة الاتصال = تحديث واحد زيادة، مهما كان اللي قبله.
    // بنقيس `bootSnapshot` مش `loadChats`: كل `_load` واحدة بتنادي
    // `bootSnapshot` مرة واحدة بالظبط، لكن `loadChats` بتتكرر جوه نفس
    // التحميل (الصفحة الأولى + الإكمال التلقائي لحد ما الشاشة تتملى)،
    // فالعدّاد ده بيقول «تحميل كام» مش «نداء كام».
    final int bootsBefore =
        repo.calls.where((call) => call == 'bootSnapshot').length;
    reconnects.add(repo.me.id);
    await tester.pumpAndSettle();
    final int bootsAfter =
        repo.calls.where((call) => call == 'bootSnapshot').length;
    expect(bootsAfter, bootsBefore + 1,
        reason: 'إعادة الاتصال لازم تعمل تحميل واحد زيادة بالظبط');
    expect(repo.calls.where((call) => call.startsWith('loadChats:')).length,
        greaterThan(afterIdle));
    await tester.pumpWidget(const SizedBox());
    await changes.close();
    await reconnects.close();
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('البحث في القايمة بكلمة مش موجودة بيقول مفيش', (tester) async {
    final repo =
        FakeRepository(chats: [savedChatSummary(), directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'حاجة مش موجودة');
    await tester.pumpAndSettle();

    expect(find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'), findsOneWidget);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('شاشة المحفوظات بتعرض المحفوظ وبتشيله', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'محفوظة')]},
    );
    repo.starred.add('m1');

    await tester.pumpWidget(app(StarredScreen(repository: repo)));
    await tester.pumpAndSettle();

    expect(find.text('محفوظة'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.star));
    await tester.pumpAndSettle();

    expect(repo.starred.contains('m1'), isFalse);
    expect(find.text('مفيش رسايل محفوظة. دوس مطوّل على أي رسالة واختار "احفظ الرسالة".'),
        findsOneWidget);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('نسخة أحدث بتظهر كشريط هادي مش نافذة كل مرة', (tester) async {
    UpdateNotice.clear();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: UpdateGate(
        configLoader: () async => const AppConfig(
          minSupportedBuild: 1,
          latestBuild: 99,
          downloadUrl: 'https://example.com/app.apk',
          releaseNotes: 'فيه حاجات جديدة',
        ),
        buildLoader: () async => 5,
        child: const Scaffold(body: Text('التطبيق')),
      ),
    ));
    await tester.pumpAndSettle();

    // مفيش نافذة بتقفل التطبيق: التحديث الاختياري إشعار، مش بوابة.
    expect(find.text('لازم تحدّث التطبيق'), findsNothing);
    expect(UpdateNotice.available.value?.build, 99);
    expect(find.text('التطبيق'), findsOneWidget);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('التنبيه بيتخزن: نفس النسخة مش بتزعج تاني', (tester) async {
    UpdateNotice.clear();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final prefs = UpdatePrefs();
    await prefs.dismiss(99);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: UpdateGate(
        prefs: prefs,
        configLoader: () async => const AppConfig(
          minSupportedBuild: 1,
          latestBuild: 99,
          downloadUrl: 'https://example.com/app.apk',
          releaseNotes: '',
        ),
        buildLoader: () async => 5,
        child: const Scaffold(body: Text('التطبيق')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(UpdateNotice.available.value, isNull);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('نسخة قديمة جدًا بتقفل التطبيق من غير زرار بعدين', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: UpdateGate(
        configLoader: () async => const AppConfig(
          minSupportedBuild: 50,
          latestBuild: 99,
          downloadUrl: 'https://example.com/app.apk',
          releaseNotes: '',
        ),
        buildLoader: () async => 5,
        child: const Scaffold(body: Text('التطبيق')),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('لازم تحدّث التطبيق'), findsOneWidget);
    expect(find.text('بعدين'), findsNothing);
    // افصل الشجرة جوه التست: مؤقتات الشاشة (شبكة الأمان كل
    // ٢٠ ثانية، وطابور الإرسال كل دقيقة) بتتقفل في dispose،
    // ولازم dispose يحصل قبل فحص «مفيش مؤقتات شغالة».
    await tester.pumpWidget(const SizedBox());
  });
}
