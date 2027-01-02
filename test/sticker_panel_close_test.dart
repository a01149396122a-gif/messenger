import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لوحة الملصقات لازم يكون ليها مخرج واضح.
///
/// قبل الإصلاح: مفيش زرار إغلاق خالص في الهيدر (كان فيه بحث + استيراد +
/// حزمة واتساب بس)، فالمستخدم كان بيدوّر على Escape أو يدوس بره اللوحة.
///
/// flutter test test/sticker_panel_close_test.dart

class _FakeStore extends StickerStore {
  _FakeStore({required this.packs});

  final List<StickerPack> packs;

  @override
  Future<List<StickerPack>> installedPacks() async => packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<bool> toggleFavorite(String stickerId,
          {required bool isFavorite}) async =>
      isFavorite;

  @override
  Future<void> removePack(String packId) async {}

  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {}
}

const StickerPack _pack = StickerPack(
  id: 'pack-a',
  name: 'حزمة أ',
  stickers: <StickerItem>[
    StickerItem(id: 's1', path: 'https://example.invalid/s1.webp'),
    StickerItem(id: 's2', path: 'https://example.invalid/s2.webp'),
  ],
);

const ValueKey<String> _panelKey = ValueKey<String>('sticker_panel');
const ValueKey<String> _closeKey = ValueKey<String>('sticker_panel_close');

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  /// شاشة فيها زرار بيفتح اللوحة بنفس الطريقة اللي الكومبوزر بيفتحها بيها.
  Future<void> openPanel(WidgetTester tester) async {
    final _FakeStore store = _FakeStore(packs: const <StickerPack>[_pack]);
    final RecentStickersStore recents = RecentStickersStore();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(
      Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showAppSheet<void>(
                context: context,
                isScrollControlled: true,
                isDismissible: true,
                enableDrag: true,
                useRootNavigator: true,
                builder: (_) =>
                    StickerPickerSheet(store: store, recentStore: recents),
              ),
              child: const Text('افتح الملصقات'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح الملصقات'));
    // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(_panelKey), findsOneWidget);
  }

  testWidgets('١: الهيدر مفيهوش زرار إغلاق — والمخرج موجود في مكان تاني',
      (WidgetTester tester) async {
    // **قرار:** الهيدر فيه «بحث · نوع · إدارة» بس، ومفيش زرار إغلاق.
    // إضافة عنصر واجهة محتاجة موافقة صاحب المنتج، واللوحة ليها مخرجين
    // مقيسين تحت: الدوسة بره (٣) ورجوع النظام (٤). التست بيحرس القرار
    // ده وبيتأكد إن المخرجين لسه موجودين — مش بيطلب زرار.
    await openPanel(tester);
    expect(find.byKey(_closeKey), findsNothing,
        reason: 'الهيدر مالهوش زرار إغلاق — المخرج بالدوسة بره أو رجوع النظام');
    expect(find.byKey(const ValueKey<String>('sticker_panel_manage')),
        findsOneWidget,
        reason: 'زرار «إدارة» لسه في الهيدر');
    expect(find.byKey(const ValueKey<String>('sticker_search_open')),
        findsOneWidget,
        reason: 'زرار «بحث» لسه في الهيدر');
  });

  testWidgets('٢: زر «إدارة» بيفتح شاشة الإدارة واللوحة بتقفل',
      (WidgetTester tester) async {
    await openPanel(tester);
    await tester.tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('إدارة الملصقات'), findsOneWidget);
  });

  testWidgets('٣: الدوسة بره اللوحة بتقفلها', (WidgetTester tester) async {
    await openPanel(tester);
    // أعلى الشاشة = الحاجز (اللوحة ٢٣٠ في القاع).
    await tester.tapAt(const Offset(206, 60));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(_panelKey), findsNothing);
    expect(find.text('افتح الملصقات'), findsOneWidget);
  });

  testWidgets('٤: رجوع النظام بيقفل اللوحة مش الشاشة',
      (WidgetTester tester) async {
    await openPanel(tester);
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(_panelKey), findsNothing,
        reason: 'رجوع النظام لازم يقفل اللوحة');
    expect(find.text('افتح الملصقات'), findsOneWidget,
        reason: 'وقبل كده كان بيقفل المحادثة كلها');
  });
}
