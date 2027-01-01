import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/stickers/saf_import.dart';
import 'package:messenger/data/stickers/saf_import_channel.dart';
import 'package:messenger/data/stickers/saf_import_service.dart';
import 'package:messenger/features/chat/sticker_folder_import_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// «الملف مش مقروء» من غير حل = طريق مسدود.
///
/// المستخدم بيشوف الملف اتخطّى في سطر الحزمة ومش عارف يعمل إيه، فالسطر
/// اللي تحت القايمة بيديه الحلول. الشرطين اللي بيتفرضوا هنا:
///   • السطر والزرار بيظهروا لما فيه ملفات متخطّية.
///   • مابيظهروش خالص لما مفيش — مفيش زرار فاضي.
class _FakeService extends StickerSafImportService {
  _FakeService(this.listing, this.packGroups);

  final SafFolderListing listing;
  final List<SafPackGroup> packGroups;

  @override
  Future<SafFolderListing?> pickFolder() async => listing;

  @override
  Future<List<SafPackGroup>> groups(SafFolderListing listing) async =>
      packGroups;
}

SafStickerFile _file(String name, {String? skipReason, String? packName}) =>
    SafStickerFile(
      uri: 'content://test/$name',
      displayName: name,
      sizeBytes: 2048,
      width: 512,
      height: 512,
      contentHash: 'h-$name',
      packId: 'p1',
      packName: packName ?? 'قطط',
      skipReason: skipReason,
    );

Widget _app(SafFolderListing listing, List<SafPackGroup> groups) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: StickerFolderImportScreen(
          service: _FakeService(listing, groups),
          uid: 'u1',
          initialListing: listing,
        ),
      ),
    );

SafFolderListing _listing(int skipped) => SafFolderListing(
      treeUri: 'content://test/tree',
      folderName: 'WhatsApp Stickers',
      files: <SafStickerFile>[
        _file('a.webp'),
        _file('b.webp'),
        for (var i = 0; i < skipped; i++)
          _file('bad-$i.webp', skipReason: 'الملف مش مقروء'),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فيه ملفات متخطّية: سطر بالعدد وزرار «إيه أعمل؟»', (tester) async {
    final listing = _listing(3);
    await tester.pumpWidget(
      _app(listing, groupSafFiles(listing.files, folderName: 'WhatsApp Stickers')),
    );
    await tester.pumpAndSettle();

    expect(find.text('٣ ملفات مش مقروءة'), findsOneWidget);
    expect(find.text('إيه أعمل؟'), findsOneWidget);
  });

  testWidgets('الزرار بيفتح شيت فيها الحلول، و«تمام» بيقفلها', (tester) async {
    final listing = _listing(3);
    await tester.pumpWidget(
      _app(listing, groupSafFiles(listing.files, folderName: 'WhatsApp Stickers')),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('إيه أعمل؟'));
    await tester.pumpAndSettle();

    expect(find.text('الملف مش مقروء'), findsOneWidget);
    expect(
      find.textContaining('.wastickers'),
      findsOneWidget,
      reason: 'الحل لازم يقول للمستخدم يعمل إيه بالظبط، مش «جرّب تاني»',
    );
    expect(find.textContaining('تشاركها من التطبيق نفسه'), findsOneWidget);

    await tester.tap(find.text('تمام'));
    await tester.pumpAndSettle();
    expect(find.text('الملف مش مقروء'), findsNothing);
  });

  testWidgets('مفيش ملفات متخطّية: مفيش سطر ولا زرار', (tester) async {
    final listing = _listing(0);
    await tester.pumpWidget(
      _app(listing, groupSafFiles(listing.files, folderName: 'WhatsApp Stickers')),
    );
    await tester.pumpAndSettle();

    expect(find.text('إيه أعمل؟'), findsNothing);
    expect(find.textContaining('مش مقروء'), findsNothing);
  });
}
