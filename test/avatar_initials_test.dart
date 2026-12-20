import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_photo_avatar.dart';

void main() {
  test('أول حرفين من الاسم', () {
    expect(ChatPhotoAvatar.initialsFor('سارة'), 'سا');
    expect(ChatPhotoAvatar.initialsFor('عبدالله خالد'), 'عخ');
    expect(ChatPhotoAvatar.initialsFor('  سارة  '), 'سا');
    expect(ChatPhotoAvatar.initialsFor(''), '?');
  });

  test('اللون ثابت لكل اسم ومختلف بين الأسماء', () {
    expect(ChatPhotoAvatar.colorFor('سارة'), ChatPhotoAvatar.colorFor('سارة'));
    final colors = <Color>{
      for (final name in <String>['سارة', 'سامي', 'سلمى', 'عبدالله', 'منى', 'كريم'])
        ChatPhotoAvatar.colorFor(name),
    };
    // أسماء مختلفة بتبدأ بنفس الحرف لازم تطلع بأكتر من لون.
    expect(colors.length, greaterThan(2));
  });

  testWidgets('بدون صورة: خلفية بلون الاسم وحرف أبيض', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: ChatPhotoAvatar(
              path: null,
              radius: 20,
              name: 'سارة',
              fallback: Icon(Icons.person),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundColor, ChatPhotoAvatar.colorFor('سارة'));
    final letter = tester.widget<Text>(find.text('سا'));
    expect(letter.style?.color, Colors.white);
  });
}
