// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/new_call_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// رندر golden لشجرة الويدجت الحقيقية لشاشة «مكالمة جديدة».
///
/// ده **مش** سكرين شوت من التطبيق شغّال: التست بيعمل pump للشاشة نفسها
/// (`NewCallScreen`) جوّه `MaterialApp` بثيم التطبيق واتجاه RTL، وبيحفظ
/// الصورة بـ`matchesGoldenFile`.
///
/// معزول بالكامل: مفيش `flutter run`، مفيش شبكة، والبيانات كلها صناعية —
/// دفتر جهات مكتوب في mock `SharedPreferences`، ومفيش `CallService` ولا
/// `Supabase` في الشجرة (الشاشة مش بتعمل أي نداء غير قراءة الدفتر المحلي).
const List<AppContact> _book = <AppContact>[
  AppContact(id: 'c1', name: 'سارة', phone: '+201001234567'),
  AppContact(id: 'c2', name: 'منى', phone: '+201112223334'),
  AppContact(id: 'c3', name: 'كريم', phone: '+201555556666'),
  AppContact(id: 'c4', name: 'أحمد عبد الرحمن', phone: '+201998887777'),
  AppContact(id: 'c5', name: 'نور', phone: '+201223334445'),
];

/// خطوط الرندر: أيقونات Material، وخط عربي حقيقي من خطوط الجهاز.
///
/// خط الاختبار الافتراضي بيرسم كل حرف مربّع، فالرندر من غيره مش بيقول
/// حاجة عن الشكل. مفيش خط في الريبو (التطبيق بياخد خط النظام)، فبنحمّل
/// اللي موجود على الجهاز؛ لو مش موجود التست بيكمّل بالخط الافتراضي.
Future<void> _loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    final icons = File(
        '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      final bytes = icons.readAsBytesSync();
      final loader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
      await loader.load();
    }
  }
  for (final String path in <String>[
    '/usr/share/fonts/truetype/noto/NotoSansArabicUI-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansArabic-Regular.ttf',
    '/usr/share/fonts/truetype/noto/NotoNaskhArabic-Regular.ttf',
  ]) {
    final file = File(path);
    if (!file.existsSync()) continue;
    final bytes = file.readAsBytesSync();
    final loader = FontLoader('Roboto')
      ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
    await loader.load();
    break;
  }
}

Widget _host(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  testWidgets('رندر: منتقي «مكالمة جديدة» — فاضي وبعد الاختيار',
      (WidgetTester tester) async {
    await _loadFonts();
    SharedPreferences.setMockInitialValues(<String, Object>{
      ContactsStore.storageKey:
          jsonEncode(_book.map((AppContact c) => c.toJson()).toList()),
    });
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(const NewCallScreen()));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/new_call_picker_412.png'));

    // نفس الشجرة بعد ما المستخدم يختار جهة: الدايرة بتمتلي والزرار بيتفعّل.
    await tester.tap(find.byKey(const Key('new-call-row-c2')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/new_call_picker_selected_412.png'));
  });
}
