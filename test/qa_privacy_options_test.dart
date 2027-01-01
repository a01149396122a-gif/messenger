import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// (ج) الخصوصية: كل اختيار في كل صف بيتحفظ فعلًا — بنختار كل قيمة ونتأكد
/// إن اللي وصل للريبو هو اللي المستخدم داس عليه، وإن الصف نفسه بقى يقولها.
const AppUser me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

FakeRepository freshRepo() {
  final repo = FakeRepository(me: me);
  repo.privacy = const PrivacySettings(
    lastSeen: PrivacyScope.everyone,
    profilePhoto: PrivacyScope.everyone,
    about: PrivacyScope.everyone,
    status: PrivacyScope.everyone,
    readReceipts: true,
    mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
  );
  return repo;
}

Future<void> pumpPrivacy(WidgetTester tester, FakeRepository repo) async {
  tester.view.physicalSize = const Size(412, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, w) => Directionality(
      textDirection: TextDirection.rtl,
      child: w ?? const SizedBox.shrink(),
    ),
    home: PrivacySettingsScreen(repository: repo),
  ));
  await tester.pumpAndSettle();
}

/// بيدوس الصف وبعدين يختار [option]، وبيرجّع الريبو بعد الحفظ.
Future<FakeRepository> pickOption(
  WidgetTester tester,
  String row,
  String option, {
  PrivacySettings? initial,
}) async {
  final repo = freshRepo();
  if (initial != null) repo.privacy = initial;
  await pumpPrivacy(tester, repo);

  await tester.ensureVisible(find.text(row));
  await tester.pumpAndSettle();
  await tester.tap(find.text(row));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('آخر ظهور: التلاتة بيتحفظوا', (tester) async {
    expect((await pickOption(tester, 'آخر ظهور', 'محدش')).privacy.lastSeen,
        PrivacyScope.nobody);
    expect(
        (await pickOption(tester, 'آخر ظهور', 'أصحابي')).privacy.lastSeen,
        PrivacyScope.contacts);
    expect(
        (await pickOption(tester, 'آخر ظهور', 'الكل')).privacy
            .lastSeen,
        PrivacyScope.everyone);
  });

  testWidgets('الصورة الشخصية: التلاتة بيتحفظوا', (tester) async {
    expect(
        (await pickOption(tester, 'الصورة الشخصية', 'محدش'))
            .privacy
            .profilePhoto,
        PrivacyScope.nobody);
    expect(
        (await pickOption(tester, 'الصورة الشخصية', 'أصحابي'))
            .privacy
            .profilePhoto,
        PrivacyScope.contacts);
  });

  testWidgets('النبذة: التلاتة بيتحفظوا', (tester) async {
    expect((await pickOption(tester, 'النبذة', 'محدش')).privacy.about,
        PrivacyScope.nobody);
    expect(
        (await pickOption(tester, 'النبذة', 'الكل')).privacy.about,
        PrivacyScope.everyone);
  });

  testWidgets('الحالة: التلاتة بيتحفظوا', (tester) async {
    expect((await pickOption(tester, 'الحالة', 'أصحابي')).privacy.status,
        PrivacyScope.contacts);
    expect((await pickOption(tester, 'الحالة', 'محدش')).privacy.status,
        PrivacyScope.nobody);
  });

  testWidgets('الصف بيعرض الاختيار الجديد بعد الحفظ', (tester) async {
    final repo = await pickOption(tester, 'آخر ظهور', 'محدش');
    expect(repo.privacy.lastSeen, PrivacyScope.nobody);
    expect(find.text('محدش'), findsWidgets,
        reason: 'الصف لازم يقول الاختيار اللي اتحفظ');
  });

  testWidgets('المدة الافتراضية: الأربعة بيتحفظوا', (tester) async {
    for (final entry in <String, int>{
      '٢٤ ساعة': 86400,
      '٧ أيام': 604800,
      '٩٠ يوم': 7776000,
      'مقفولة': 0,
    }.entries) {
      final repo = await pickOption(
        tester,
        'الرسائل المختفية الافتراضية',
        entry.key,
        initial: const PrivacySettings(
          defaultDisappearingSeconds: 86400,
          hasDefaultDisappearing: true,
        ),
      );
      expect(repo.privacy.defaultDisappearingSeconds, entry.value,
          reason: 'اختيار «${entry.key}» لازم يوصل ${entry.value}');
    }
  });

  testWidgets('علامات القراءة: تقفيل وفتح تاني', (tester) async {
    final repo = freshRepo();
    await pumpPrivacy(tester, repo);
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isFalse);

    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isTrue);
  });

  testWidgets('قفل وفتح علامات القراءة مابيغيّرش آخر ظهور', (tester) async {
    final repo = freshRepo();
    repo.privacy = const PrivacySettings(
      lastSeen: PrivacyScope.contacts,
      readReceipts: true,
    );
    await pumpPrivacy(tester, repo);

    // نقفل القراءة: آخر ظهور بيفضل «أصحابي» — مفيش ربط بين الإعدادين.
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isFalse);
    expect(repo.privacy.lastSeen, PrivacyScope.contacts,
        reason: 'قفل القراءة مابيقفلش آخر ظهور');

    // نفتحها تاني: القراءة بترجع، وآخر ظهور زي ما هو.
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    expect(repo.privacy.readReceipts, isTrue);
    expect(repo.privacy.lastSeen, PrivacyScope.contacts);
  });

  // علامات القراءة وآخر ظهور **مستقلين** (`_save` في
  // `privacy_settings_screen.dart`: الربط على طريقة واتساب اتشال لأن
  // المستخدم كان بيلاقي «محدش» مقفولة عليه من غير ما يطلبها).
  testWidgets('قفل علامات القراءة مابيغيّرش آخر ظهور', (tester) async {
    final repo = freshRepo();
    repo.privacy = const PrivacySettings(
      lastSeen: PrivacyScope.everyone,
      readReceipts: true,
    );
    await pumpPrivacy(tester, repo);
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();

    expect(repo.privacy.readReceipts, isFalse);
    expect(repo.privacy.lastSeen, PrivacyScope.everyone,
        reason: 'قفل القراءة مابيقفلش آخر ظهور — الإعدادين مستقلين');
    expect(repo.savedPrivacyFields, <String>{'read_receipts'},
        reason: 'الحفظ بيبعت الحقل اللي اتغيّر بس');
  });

  testWidgets('لو آخر ظهور كان مقفول أصلًا، فتح القراءة مابيغيّرش حاجة',
      (tester) async {
    final repo = freshRepo();
    repo.privacy = const PrivacySettings(
      lastSeen: PrivacyScope.nobody,
      readReceipts: true,
    );
    await pumpPrivacy(tester, repo);
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('علامات القراءة'));
    await tester.pumpAndSettle();

    expect(repo.privacy.lastSeen, PrivacyScope.nobody,
        reason: 'مايفتحش آخر ظهور من نفسه — ده اختيار المستخدم');
    expect(repo.privacy.readReceipts, isTrue,
        reason: 'التبديل التاني رجّع القراءة');
  });
}
