// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/wa_switch.dart';
import 'package:messenger/features/settings/settings_kit.dart';
import 'package:messenger/features/settings/settings_widgets.dart';
import 'package:messenger/theme/app_theme.dart';

/// قياسات صف الإعدادات من مرجع واتساب (القسم س-2) — الأرقام اللي المفروض
/// الصفوف تطلع بيها، مكتوبة هنا عشان الاختبار يقيس الشجرة المرسومة عليها
/// مش يقرا نفس الثابت اللي الكود بيقراه.
const double _rowOneLine = 48;
const double _rowTwoLine = 60;

/// صف SettingsTile القديم (ListTile): الحشو الرأسي بقى 16dp، فالارتفاع
/// المقيس بقى 2×16+24 = 56 للسطر الواحد، و2×16+24+17 = 73 لسطرين.
/// (الـkit الجديد مش بيقرا الحشو ده، فقياساته فضلت 48/60.)
const double _listTileOneLine = 56;
const double _listTileTwoLine = 73;

/// سطر العنوان: 16sp × 1.5 (listTitle).
const double _titleLine = 24;

/// سطر الشرح: 14sp × 1.32.
const double _subtitleLine = 14 * 1.32;

/// حشو الصف رأسيًا في س-2.
const double _padV = 8;

/// شرح من 3 سطور — نفس شرح صف «انضم إلى الإصدار التجريبي» في المرجع.
/// السطور مكتوبة صريحة عشان الحالة تفضل 3 سطور مهما اتغير الخط أو العرض.
const String _longSubtitle = 'استمتع بالخصائص الجديدة قبل طرحها.\n'
    'وأبلغ عن الأخطاء باستخدام قسم\n'
    'اتصل بنا الموجود بالأعلى.';

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: SizedBox(width: 400, child: child),
          ),
        ),
      ),
    );

/// عدد سطور فقرة نصية مرسومة.
int _lines(WidgetTester tester, String text, double lineHeight) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return (paragraph.size.height / lineHeight).round();
}

void main() {
  group('صف الإعدادات: الارتفاع', () {
    testWidgets('صف بسطر واحد = 48', (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            onTap: () {},
          ),
        ]),
      ));
      expect(tester.getSize(find.byType(SettingsKitTile)).height, _rowOneLine);
    });

    testWidgets('صف بسطرين = 60', (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.visibility_off_outlined,
            title: 'آخر ظهور',
            subtitle: 'من شاف آخر ظهور',
            onTap: () {},
          ),
        ]),
      ));
      expect(tester.getSize(find.byType(SettingsKitTile)).height, _rowTwoLine);
    });

    testWidgets('صف شرحه 3 سطور بيكبر ومش بيتقص', (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.new_releases_outlined,
            title: 'انضم إلى الإصدار التجريبي',
            subtitle: _longSubtitle,
            onTap: () {},
          ),
        ]),
      ));

      expect(_lines(tester, _longSubtitle, _subtitleLine), 3);
      // النص اترسم كله: مفيش «...» ولا سطر اتقص.
      expect(
        tester.renderObject<RenderParagraph>(find.text(_longSubtitle))
            .didExceedMaxLines,
        isFalse,
      );
      final textHeight = tester.getSize(find.text(_longSubtitle)).height;
      // الصف زاد بقدر الشرح: 24 عنوان + الشرح كله + الحشو، مش واقف عند 60.
      expect(
        tester.getSize(find.byType(SettingsKitTile)).height,
        closeTo(_titleLine + textHeight + _padV * 2, 0.6),
      );
      expect(tester.getSize(find.byType(SettingsKitTile)).height,
          greaterThan(_rowTwoLine));
    });

    testWidgets('صف السويتش: 48 بسطر واحد و60 بسطرين', (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitSwitch(
            icon: Icons.download_outlined,
            title: 'تحميل تلقائي',
            value: true,
            onChanged: (_) {},
          ),
          SettingsKitSwitch(
            icon: Icons.mic_none_outlined,
            title: 'رسائل صوتية',
            subtitle: 'اسمع الرسائل الصوتية تلقائيًا',
            value: false,
            onChanged: (_) {},
          ),
        ]),
      ));
      final rows = tester.widgetList<SettingsKitSwitch>(
        find.byType(SettingsKitSwitch),
      );
      expect(rows.length, 2);
      expect(
        tester.getSize(find.byType(SettingsKitSwitch).first).height,
        _rowOneLine,
      );
      expect(
        tester.getSize(find.byType(SettingsKitSwitch).last).height,
        _rowTwoLine,
      );
    });

    testWidgets('سويتش على صف بشرح 3 سطور بيفضل متمركز رأسيًا',
        (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitSwitch(
            icon: Icons.new_releases_outlined,
            title: 'انضم إلى الإصدار التجريبي',
            subtitle: _longSubtitle,
            value: false,
            onChanged: (_) {},
          ),
        ]),
      ));
      final row = tester.getRect(find.byType(SettingsKitSwitch));
      final sw = tester.getRect(find.byType(WaSwitch));
      expect(row.height, greaterThan(_rowTwoLine));
      expect(sw.center.dy, closeTo(row.center.dy, 1));
    });
  });

  group('صف الإعدادات: الأيقونة', () {
    testWidgets('أيقونة عريانة 24×24، من غير مربع 36 ملوّن', (tester) async {
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            onTap: () {},
          ),
        ]),
      ));
      // أول أيقونة في الصف = أيقونة الصف (التانية سهم الـchevron).
      final icon = find
          .descendant(
            of: find.byType(SettingsKitTile),
            matching: find.byType(Icon),
          )
          .first;
      expect(tester.getSize(icon), const Size(24, 24));

      // مفيش أي صندوق 36×36 (أو أي حاوية أكبر من الأيقونة) بين الأيقونة
      // والصف — يعني مفيش مربع ملوّن حوالينها.
      final boxes = <Size>[];
      tester.element(icon).visitAncestorElements((element) {
        if (element.widget is SettingsKitTile) return false;
        final object = element.renderObject;
        if (object is RenderBox && object.hasSize) boxes.add(object.size);
        return true;
      });
      expect(
        boxes.where((s) => s.width >= 30 && s.width <= 40 && s.height >= 30),
        isEmpty,
        reason: 'فيه حاوية ~36 حوالين الأيقونة',
      );

      // النص بقى أقرب للأيقونة: الحشو 24 + أيقونة 24 + مسافة 12 = 60.
      final row = tester.getRect(find.byType(SettingsKitTile));
      final title = tester.getRect(find.text('الخصوصية'));
      expect(row.right - title.right, closeTo(60, 1));
    });

    testWidgets('SettingsTile (ListTile) أيقونته 24×24 كمان', (tester) async {
      await tester.pumpWidget(_app(
        SettingsCard(children: <Widget>[
          SettingsTile(icon: Icons.lock_outline, title: 'الخصوصية', onTap: () {}),
        ]),
      ));
      final icon = find
          .descendant(
            of: find.byType(SettingsTile),
            matching: find.byType(Icon),
          )
          .first;
      expect(tester.getSize(icon), const Size(24, 24));
    });
  });

  group('SettingsTile (ListTile): الارتفاع', () {
    testWidgets('56 بسطر واحد و73 بسطرين', (tester) async {
      await tester.pumpWidget(_app(
        SettingsCard(children: <Widget>[
          SettingsTile(icon: Icons.lock_outline, title: 'الخصوصية', onTap: () {}),
          SettingsTile(
            icon: Icons.visibility_off_outlined,
            title: 'آخر ظهور',
            subtitle: 'من شاف آخر ظهور',
            onTap: () {},
          ),
        ]),
      ));
      final rows = find.byType(SettingsTile);
      expect(tester.getSize(rows.first).height, _listTileOneLine);
      expect(tester.getSize(rows.last).height, _listTileTwoLine);
    });

    testWidgets('شرح 3 سطور بيكبر ومش بيتقص', (tester) async {
      await tester.pumpWidget(_app(
        SettingsCard(children: <Widget>[
          SettingsTile(
            icon: Icons.new_releases_outlined,
            title: 'انضم إلى الإصدار التجريبي',
            subtitle: _longSubtitle,
            subtitleMaxLines: 3,
            onTap: () {},
          ),
        ]),
      ));
      // سطر الشرح في الـListTile = 17 (14sp + 3dp) مش 18.5.
      expect(_lines(tester, _longSubtitle, 17), 3);
      expect(
        tester.renderObject<RenderParagraph>(find.text(_longSubtitle))
            .didExceedMaxLines,
        isFalse,
      );
      expect(
        tester.getSize(find.byType(SettingsTile)).height,
        greaterThan(_rowTwoLine),
      );
    });
  });

  group('سلوك الصف زي ما هو', () {
    testWidgets('الضغط على الصف بينادي onTap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            subtitle: 'من شاف آخر ظهور',
            value: 'الكل',
            onTap: () => taps++,
          ),
        ]),
      ));
      await tester.tap(find.text('الخصوصية'));
      await tester.pump();
      expect(taps, 1);
      // القيمة والسهم لسه بيترسموا في الصف.
      expect(find.text('الكل'), findsOneWidget);
    });

    testWidgets('الضغط على صف السويتش بيقلب القيمة', (tester) async {
      final seen = <bool>[];
      await tester.pumpWidget(_app(
        SettingsKitCard(children: <Widget>[
          SettingsKitSwitch(
            icon: Icons.download_outlined,
            title: 'تحميل تلقائي',
            value: true,
            onChanged: seen.add,
          ),
        ]),
      ));
      await tester.tap(find.text('تحميل تلقائي'));
      await tester.pump();
      expect(seen, <bool>[false]);
    });

    testWidgets('SettingsTile بيفضل بينادي onTap', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_app(
        SettingsCard(children: <Widget>[
          SettingsTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            onTap: () => taps++,
          ),
        ]),
      ));
      await tester.tap(find.text('الخصوصية'));
      await tester.pump();
      expect(taps, 1);
    });
  });

  group('رندر', () {
    Future<void> shoot(WidgetTester tester, String name, Widget body) async {
      tester.view.physicalSize = const Size(440, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(body));
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/$name.png'),
      );
    }

    testWidgets('قالب الإعدادات (SettingsKit)', (tester) async {
      await shoot(
        tester,
        'settings_row_chrome_kit',
        SettingsKitCard(children: <Widget>[
          SettingsKitTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            value: 'الكل',
            onTap: () {},
          ),
          SettingsKitTile(
            icon: Icons.visibility_off_outlined,
            title: 'آخر ظهور',
            subtitle: 'من شاف آخر ظهور',
            onTap: () {},
          ),
          SettingsKitSwitch(
            icon: Icons.download_outlined,
            title: 'تحميل تلقائي',
            value: true,
            onChanged: (_) {},
          ),
          SettingsKitTile(
            icon: Icons.new_releases_outlined,
            title: 'انضم إلى الإصدار التجريبي',
            subtitle: _longSubtitle,
            onTap: () {},
          ),
        ]),
      );
    });

    testWidgets('صفوف الشاشات القديمة (SettingsTile)', (tester) async {
      await shoot(
        tester,
        'settings_row_chrome_listtile',
        SettingsCard(children: <Widget>[
          SettingsTile(
            icon: Icons.lock_outline,
            title: 'الخصوصية',
            value: 'الكل',
            onTap: () {},
          ),
          SettingsTile(
            icon: Icons.visibility_off_outlined,
            title: 'آخر ظهور',
            subtitle: 'من شاف آخر ظهور',
            onTap: () {},
          ),
          SettingsSwitchTile(
            icon: Icons.download_outlined,
            title: 'تحميل تلقائي',
            value: true,
            onChanged: (_) {},
          ),
        ]),
      );
    });
  });
}
