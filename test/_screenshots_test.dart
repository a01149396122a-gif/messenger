import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_delete_dialog.dart';
import 'package:messenger/features/status/status_report_sheet.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/features/status/status_viewers_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

Future<void> _loadFonts() async {
  final loader = FontLoader('IBMPlexSansArabic');
  for (final weight in <String>['400', '500', '600', '700']) {
    final data = await rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf');
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final iconFile = File(
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.sublistView(iconFile.readAsBytesSync())),
    );
    await icons.load();
  }
}

ImageProvider _avatar(String name) =>
    MemoryImage(File('test/assets/avatars/$name.jpg').readAsBytesSync());

void main() {
  final now = DateTime(2026, 12, 20, 21, 42);
  const me = AppUser(id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

  final avatars = <String, ImageProvider>{
    'me': _avatar('person_1'),
    'b': _avatar('person_2'),
    'c': _avatar('person_3'),
    'd': _avatar('person_4'),
    'e': _avatar('person_5'),
    'f': _avatar('person_6'),
  };

  setUpAll(() async {
    await _loadFonts();
  });

  StatusFeed feed() => StatusFeed(
        items: <StatusItem>[
          fakeTextStatus(id: 'm1', userId: 'me', text: 'حالتي', createdAt: now.subtract(const Duration(hours: 3))),
          fakeTextStatus(id: 'b1', userId: 'b', createdAt: now.subtract(const Duration(hours: 2))),
          fakeTextStatus(id: 'b2', userId: 'b', createdAt: now.subtract(const Duration(hours: 1))),
          fakeTextStatus(id: 'c1', userId: 'c', createdAt: now.subtract(const Duration(hours: 4))),
          fakeTextStatus(id: 'd1', userId: 'd', createdAt: now.subtract(const Duration(hours: 5))),
          fakeTextStatus(id: 'e1', userId: 'e', createdAt: now.subtract(const Duration(hours: 6))),
          fakeTextStatus(id: 'f1', userId: 'f', createdAt: now.subtract(const Duration(hours: 7))),
        ],
        authors: <String, StatusAuthor>{
          'me': fakeAuthor('me', 'عبدالله'),
          'b': fakeAuthor('b', 'باسم'),
          'c': fakeAuthor('c', 'كريم'),
          'd': fakeAuthor('d', 'مصطفى'),
          'e': fakeAuthor('e', 'سارة'),
          'f': fakeAuthor('f', 'نور'),
        },
        mySeenIds: <String>{'c1', 'e1', 'f1'},
      );

  Widget wrap(Widget child, ThemeData theme) => MaterialApp(
        theme: theme,
        debugShowCheckedModeBanner: false,
        builder: (context, widget) => Directionality(
          textDirection: TextDirection.rtl,
          child: widget ?? const SizedBox.shrink(),
        ),
        home: child,
      );

  Future<void> shoot(WidgetTester tester, Widget app, String name) async {
    await tester.binding.setSurfaceSize(const Size(390, 780));
    await tester.pumpWidget(app);
    await tester.pump();
    // فك ترميز صور الأفاتار قبل اللقطة (الاختبار بيجمّد الوقت، فالصورة
    // ممكن تتلقط قبل ما تظهر).
    await tester.runAsync(() async {
      for (final provider in avatars.values) {
        await precacheImage(provider, tester.element(find.byType(MaterialApp)));
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  List<Widget> chatRows(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    final bg = dark ? const Color(0xFF0E1512) : Colors.white;
    final fg = dark ? const Color(0xFFF0F5F2) : const Color(0xFF121815);
    final sub = dark ? const Color(0xFFA8B5AE) : const Color(0xFF525D57);
    return <Widget>[
      for (final row in <List<String>>[
        <String>['باسم', 'تمام، أشوفك بكرة', '9:38 م'],
        <String>['كريم', 'ابعتلي الملف لما تجهز', '9:20 م'],
        <String>['شغل — فريق التطوير', 'اجتماع الساعة ٧', '8:55 م'],
      ])
        Container(
          color: bg,
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: Color(statusAvatarColorValue(row[0])),
              child: Text(
                row[0].substring(0, 1),
                style: const TextStyle(
                  fontFamily: 'IBMPlexSansArabic',
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            title: Text(
              row[0],
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            subtitle: Text(
              row[1],
              style: TextStyle(fontFamily: 'IBMPlexSansArabic', color: sub),
            ),
            trailing: Text(
              row[2],
              style: TextStyle(
                fontFamily: 'IBMPlexSansArabic',
                fontSize: 11,
                color: sub,
              ),
            ),
          ),
        ),
    ];
  }

  testWidgets('tray light', (tester) async {
    await shoot(
      tester,
      wrap(
        Scaffold(
          backgroundColor: Colors.white,
          body: Column(
            children: <Widget>[
              StatusTray(
                repository: FakeStatusRepository(feed: feed()),
                me: me,
                now: () => now,
                avatarImages: avatars,
              ),
              const Divider(height: 1),
              ...chatRows(AppTheme.light()),
            ],
          ),
        ),
        AppTheme.light(),
      ),
      'tray_light',
    );
  });

  testWidgets('tray dark', (tester) async {
    await shoot(
      tester,
      wrap(
        Scaffold(
          backgroundColor: const Color(0xFF0E1512),
          body: Column(
            children: <Widget>[
              StatusTray(
                repository: FakeStatusRepository(feed: feed()),
                me: me,
                now: () => now,
                avatarImages: avatars,
              ),
              const Divider(height: 1),
              ...chatRows(AppTheme.dark()),
            ],
          ),
        ),
        AppTheme.dark(),
      ),
      'tray_dark',
    );
  });

  List<StatusGroup> groups({bool mine = false}) => <StatusGroup>[
        StatusGroup(
          author: mine ? fakeAuthor('me', 'عبدالله') : fakeAuthor('b', 'باسم'),
          items: <StatusItem>[
            StatusItem(
              id: mine ? 'm1' : 'b1',
              userId: mine ? 'me' : 'b',
              kind: 'text',
              text: mine ? 'حالة ليا أنا' : 'خلصت المشروع أخيرًا\nالحمد لله',
              backgroundColor: 0xFF0F4C33,
              createdAt: now.subtract(const Duration(minutes: 15)),
              expiresAt: now.add(const Duration(hours: 23)),
            ),
            StatusItem(
              id: mine ? 'm2' : 'b2',
              userId: mine ? 'me' : 'b',
              kind: 'text',
              text: 'وتانية كمان',
              backgroundColor: 0xFF6D28D9,
              createdAt: now.subtract(const Duration(minutes: 5)),
              expiresAt: now.add(const Duration(hours: 23)),
            ),
          ],
          seenIds: const <String>{},
        ),
      ];

  testWidgets('viewer dark', (tester) async {
    await shoot(
      tester,
      wrap(
        StatusViewerScreen(
          groups: groups(),
          initialGroup: 0,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 30),
          avatarImages: avatars,
        ),
        AppTheme.dark(),
      ),
      'viewer_dark',
    );
  });

  testWidgets('viewer mine dark', (tester) async {
    await shoot(
      tester,
      wrap(
        StatusViewerScreen(
          groups: groups(mine: true),
          initialGroup: 0,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 30),
          avatarImages: avatars,
        ),
        AppTheme.dark(),
      ),
      'viewer_mine_dark',
    );
  });

  testWidgets('viewer light', (tester) async {
    await shoot(
      tester,
      wrap(
        StatusViewerScreen(
          groups: groups(),
          initialGroup: 0,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 30),
          avatarImages: avatars,
        ),
        AppTheme.light(),
      ),
      'viewer_light',
    );
  });

  testWidgets('viewers sheet light', (tester) async {
    final repo = FakeStatusRepository()
      ..viewersByStatus = <String, List<StatusViewer>>{
        'm1': <StatusViewer>[
          StatusViewer(userId: 'd', displayName: 'مصطفى', viewedAt: DateTime(2026, 12, 20, 21, 41)),
          StatusViewer(userId: 'c', displayName: 'كريم', viewedAt: DateTime(2026, 12, 20, 21, 39)),
          StatusViewer(userId: 'b', displayName: 'باسم', viewedAt: DateTime(2026, 12, 20, 21, 34)),
        ],
      };
    await shoot(
      tester,
      wrap(
        Scaffold(
          backgroundColor: const Color(0xFF0F4C33),
          body: StatusViewersSheet(
            repository: repo,
            statusId: 'm1',
            now: () => now,
            avatarImages: avatars,
          ),
        ),
        AppTheme.light(),
      ),
      'viewers_sheet_light',
    );
  });

  testWidgets('delete dialog dark', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 780));
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: const Color(0xFF0F4C33),
            body: Center(
              child: ElevatedButton(
                onPressed: () => showStatusDeleteDialog(context),
                child: const Text('حذف'),
              ),
            ),
          ),
        ),
        AppTheme.dark(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('حذف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/delete_dialog_dark.png'),
    );
  });

  testWidgets('composer light', (tester) async {
    await shoot(
      tester,
      wrap(
        StatusComposerScreen(repository: FakeStatusRepository()),
        AppTheme.light(),
      ),
      'composer_light',
    );
    await tester.enterText(find.byType(TextField), 'أول حالة ليا على رسايل');
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/composer_light_typed.png'),
    );
  });

  testWidgets('composer dark typed', (tester) async {
    await shoot(
      tester,
      wrap(
        StatusComposerScreen(repository: FakeStatusRepository()),
        AppTheme.dark(),
      ),
      'composer_dark',
    );
    await tester.enterText(find.byType(TextField), 'حالة بالليل');
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/composer_dark_typed.png'),
    );
  });

  testWidgets('report sheet light', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 780));
    await tester.pumpWidget(
      wrap(
        Builder(
          builder: (context) => Scaffold(
            backgroundColor: const Color(0xFF0F4C33),
            body: Center(
              child: ElevatedButton(
                onPressed: () => showStatusReportSheet(
                  context,
                  onReport: (reason, alsoMute) async {},
                ),
                child: const Text('إبلاغ'),
              ),
            ),
          ),
        ),
        AppTheme.light(),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('إبلاغ'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/report_sheet_light.png'),
    );
  });
}
