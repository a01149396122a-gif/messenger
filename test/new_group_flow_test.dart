import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_photo.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إنشاء مجموعة: اختيار أعضاء ← اسم (+صورة) ← إنشاء.
///
/// الأرقام اللي بيتأكد منها الاختبار من `0x7f0e0522.xml`:
/// صف 76dp، أفاتار 48dp، علامة اختيار 24dp.

const List<ContactMatch> _contacts = <ContactMatch>[
  ContactMatch(
    userId: 'u-sara',
    username: 'sara',
    displayName: 'سارة',
    contactName: 'سارة',
  ),
  ContactMatch(
    userId: 'u-omar',
    username: 'omar',
    displayName: 'عمر',
    contactName: 'عمر',
  ),
  ContactMatch(
    userId: 'u-hala',
    username: 'hala',
    displayName: 'هالة',
    contactName: 'هالة',
  ),
];

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

/// أصغر PNG صالح (1×1) — الصورة المعروضة لازم تتفك فعلًا.
final Uint8List _pngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  tearDown(() {
    GroupPhoto.debugPicker = null;
    GroupPhoto.debugUpload = null;
  });

  Future<FakeRepository> open(WidgetTester tester,
      {List<ContactMatch> contacts = _contacts}) async {
    final repo = FakeRepository();
    await tester.pumpWidget(_app(NewGroupScreen(
      repository: repo,
      me: repo.me,
      contactsLoader: (_) async => contacts,
    )));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('الأرقام من الـAPK: صف 76 وأفاتار 48 وعلامة 24', (tester) async {
    await open(tester);

    // صف جهة الاتصال: `contactpicker_row_container` minHeight 76dp.
    final row = find
        .ancestor(of: find.text('سارة'), matching: find.byType(InkWell))
        .first;
    expect(tester.getSize(row).height, greaterThanOrEqualTo(76));

    // أفاتار الصف 48dp (`contactpicker_row_photo`).
    final avatar = find.byType(UserAvatar);
    expect(avatar, findsWidgets);
    expect(tester.getSize(avatar.first).width, 48);
    expect(tester.getSize(avatar.first).height, 48);

    // علامة الاختيار 24dp (`selection_check`).
    final check = find.byIcon(Icons.radio_button_unchecked).first;
    expect(tester.getSize(check).width, 24);
    expect(tester.getSize(check).height, 24);
  });

  testWidgets('اختيار عضوين بيملّي الشرائح ويفتح الاسم', (tester) async {
    await open(tester);

    // مفيش اختيار: «التالي» مقفول (بقى دايرة Material + InkWell).
    expect(
      tester.widget<InkWell>(find.byKey(const Key('new-group-next'))).onTap,
      isNull,
    );

    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عمر'));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byKey(const Key('new-group-next')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      tester.widget<InkWell>(find.byKey(const Key('new-group-next'))).onTap,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('new-group-next')));
    await tester.pumpAndSettle();
    // خطوة الاسم: حقل الاسم + قايمة الأعضاء المختارين (أنا + ٢).
    expect(find.text('الأعضاء (3)'), findsOneWidget);
    expect(find.text('إنشاء المجموعة'), findsOneWidget);
  });

  testWidgets('الإنشاء بينادي السيرفر بالاسم والأعضاء الصح', (tester) async {
    final repo = await open(tester);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هالة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-group-next')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'شلة الشغل');
    await tester.tap(find.text('إنشاء المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('createGroupChat:شلة الشغل'));
    // مفيش صورة: مفيش نداء رفع ولا حفظ صورة.
    expect(repo.calls.where((c) => c.startsWith('setChatPhoto')), isEmpty);
  });

  testWidgets('اسم فاضي: رسالة والإنشاء مبيحصلش', (tester) async {
    final repo = await open(tester);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-group-next')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إنشاء المجموعة'));
    await tester.pumpAndSettle();

    expect(find.text('اكتب اسم للمجموعة'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('createGroupChat')), isEmpty);
  });

  testWidgets('صورة المجموعة بتترفع وتتحفظ على المحادثة', (tester) async {
    final repo = await open(tester);
    GroupPhoto.debugPicker = (_) async => _pngBytes;
    GroupPhoto.debugUpload = ({
      required String chatId,
      required String uid,
      required Uint8List jpeg,
    }) async =>
        'chat-media/$chatId/$uid/group.jpg';

    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-group-next')));
    await tester.pumpAndSettle();

    // الكاميرا على دايرة الصورة.
    await tester.tap(find.byIcon(Icons.photo_camera).first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'بال صورة');
    await tester.tap(find.text('إنشاء المجموعة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('createGroupChat:بال صورة'));
    expect(repo.calls, contains('setChatPhoto:group-new'));
  });

  testWidgets('البحث باليوزرنيم بيضيف عضو حقيقي', (tester) async {
    final repo = await open(tester, contacts: const <ContactMatch>[]);
    await tester.enterText(find.byType(TextField).first, 'mona');
    await tester.pumpAndSettle();

    expect(find.text('أضف @mona'), findsOneWidget);
    await tester.tap(find.text('أضف @mona'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('findByUsername:mona'));
    // المستخدم اللي رجع من السيرفر بقى مختار.
    expect(
      find.descendant(
        of: find.byKey(const Key('new-group-next')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('يوزرنيم مش موجود: رسالة عربية ومفيش اختيار', (tester) async {
    final repo = _NoSuchUserRepo();
    await tester.pumpWidget(_app(NewGroupScreen(
      repository: repo,
      me: repo.me,
      contactsLoader: (_) async => const <ContactMatch>[],
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'ghost');
    await tester.pumpAndSettle();
    await tester.tap(find.text('أضف @ghost'));
    await tester.pumpAndSettle();

    // الرسالة عربية وواضحة، ومفيش عضو اتضاف.
    expect(find.text('مفيش حد بالاسم ده'), findsOneWidget);
    // مفيش عضو اتضاف: زرار «التالي» لسه مقفول.
    expect(
      tester.widget<InkWell>(find.byKey(const Key('new-group-next'))).onTap,
      isNull,
    );
  });
}

/// ريبو مش لاقي أي يوزرنيم — حالة «مفيش حد بالاسم ده».
class _NoSuchUserRepo extends FakeRepository {
  @override
  Future<AppUser?> findByUsername(String username) async {
    calls.add('findByUsername:$username');
    return null;
  }
}
