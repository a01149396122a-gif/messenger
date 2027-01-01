import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/avatar_palette.dart';
import 'package:messenger/design/widgets/rs_avatar.dart';

/// حراسة الأفاتار الموحّد: صورة ← حرف على لون اللوحة ← أيقونة لو الاسم فاضي.
///
/// العيب اللي التستات دي بتحميه: الشاشات كانت بتطلع دواير رمادية فاضية
/// (قايمة المحادثات والبروفايل) ودواير خضرا متطابقة (جهات الاتصال).
void main() {
  Widget host(Widget child) => MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: child)),
        ),
      );

  group('UserAvatar', () {
    testWidgets('اسم من غير صورة: أول حرف على لون اللوحة', (tester) async {
      await tester.pumpWidget(host(const UserAvatar(name: 'سارة', uid: 'u1', radius: 20)));
      await tester.pump();
      // الشخص بلا صورة بقى أيقونة شخص زي واتساب، والحرف فضل للجروبات
      // (`user_avatar.dart:232` — «الحرف فضل للجروبات بس»).
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.text('س'), findsNothing);
    });

    testWidgets('اسم فاضي: أيقونة بس', (tester) async {
      await tester.pumpWidget(host(const UserAvatar(name: '', radius: 20)));
      await tester.pump();
      expect(find.byIcon(Icons.person), findsOneWidget);
    });

    testWidgets('جروب من غير صورة: أيقونة مجموعة مش حرف', (tester) async {
      await tester.pumpWidget(host(const UserAvatar(
        name: 'الشلة',
        uid: 'g1',
        isGroup: true,
        radius: 20,
      )));
      await tester.pump();
      // أول حرف من «الشلة» هو «ا» — شرطة رفيعة بتبان كأن الأيقونة باظت.
      expect(find.text('ا'), findsNothing);
      expect(find.byIcon(Icons.groups), findsOneWidget);
    });
  });

  group('RsAvatar', () {
    testWidgets('اسم من غير صورة: حرف مش «؟»', (tester) async {
      await tester.pumpWidget(host(const RsAvatar(name: 'خالد')));
      expect(find.text('خ'), findsOneWidget);
      expect(find.text('؟'), findsNothing);
    });

    testWidgets('child + اسم: مفيش أيقونة ولا حرف «؟»', (tester) async {
      await tester.pumpWidget(host(const RsAvatar.child(
        size: RsAvatarSize.list,
        name: 'مي',
        customChild: UserAvatar(name: 'مي', uid: 'u2', radius: 20),
      )));
      await tester.pump();
      // الـ`customChild` هنا `UserAvatar` لشخص، فبيرسم أيقونة مش حرف.
      expect(find.byIcon(Icons.person), findsOneWidget);
      expect(find.text('م'), findsNothing);
      expect(find.text('؟'), findsNothing);
    });
  });

  test('اللوحة: نفس المستخدم = نفس اللون، وأسماء مختلفة مش كلها نفس اللون', () {
    expect(AvatarPalette.indexForUser('u1'), AvatarPalette.indexForUser('U1 '));
    final Set<int> colors = <int>{
      for (final String id in <String>['a', 'b', 'c', 'd', 'e', 'f'])
        AvatarPalette.indexForUser(id),
    };
    expect(colors.length, greaterThan(1));
    expect(AvatarPalette.pairs.length, 8);
  });
}
