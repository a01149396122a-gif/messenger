// test-quality: بيانات: أسماء بريستات خلفية الدردشة للقارئ الصوتي — قايمة أسماء، مفيش فعل واجهة
// سبب الملف: عيب وصول مؤكد. الست سواتشات بتاعة خلفية الدردشة كانت كلها
// بتتسمى «لون واحد» (والتدرّجين «تدرّج لونين»)، فقارئ الشاشة بيقرا ست
// أزرار بنفس الاسم بالحرف والمستخدم مش قادر يفرّق بينهم.
//
// القاعدة: كل بريست في القايمة لازم ياخد اسم مختلف — والاسم لازم يكون
// مشتق من اللون نفسه، مش ثابت لكل نوع.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/domain/models/chat_wallpaper.dart';

void main() {
  test('أسماء بريستات الخلفية كلها مختلفة (الوضع الغامق)', () {
    final labels =
        appWallpaperPresetsDark.map(wallpaperPresetLabel).toList();
    expect(labels.toSet().length, labels.length,
        reason: 'في اسمين متكررين: $labels');
  });

  test('أسماء بريستات الخلفية كلها مختلفة (الوضع الفاتح)', () {
    final labels =
        appWallpaperPresetsLight.map(wallpaperPresetLabel).toList();
    expect(labels.toSet().length, labels.length,
        reason: 'في اسمين متكررين: $labels');
  });

  test('الاسم بيقول اللون مش نوعه بس', () {
    const a = ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0B0E11');
    const b = ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0E1A14');
    expect(wallpaperPresetLabel(a), isNot(wallpaperPresetLabel(b)));
    expect(wallpaperPresetLabel(a), 'لون أسود');
    expect(wallpaperPresetLabel(b), 'لون أخضر غامق');
  });
}
