// البلاغ بيعرض المحتوى الحقيقي: صورة/فيديو/صوت/ملصق/نص، و«المحتوى مش
// متاح» لما الرسالة أو الميديا مش موجودة (patch_139 + شاشة المراجعة).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/report_media_preview.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/media_viewer.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// صورة PNG صالحة 1×1 — كفاية إن الكاش يلاقي ملف ويتفك من غير شبكة.
final Uint8List _pngBytes = Uint8List.fromList(<int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

class _FakeReports implements ReportsRepository {
  _FakeReports(this.items);

  final List<ContentReport> items;

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async =>
      items.where((ContentReport r) {
        if (kind != null && r.targetKind != kind) return false;
        if (status != null && r.status != status) return false;
        return true;
      }).toList();

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {}
}

ContentReport _report({
  String id = 'r1',
  String kind = 'message',
  String preview = '',
  String? messageType = 'text',
  String? mediaPath,
  String? mediaBucket,
  String? mediaMime,
  String? thumbPath,
  int durationMs = 0,
  bool isSticker = false,
  String? mediaState = 'ok',
  String caption = '',
  String targetName = 'خالد',
  String? avatarPath,
  String? targetUser = 'u1',
}) =>
    ContentReport(
      id: id,
      targetKind: kind,
      reason: 'إساءة أو كراهية',
      createdAt: DateTime(2026, 12, 24, 4, 46),
      reporterName: 'سارة',
      targetUserId: targetUser,
      targetPreview: preview,
      messageType: messageType,
      mediaPath: mediaPath,
      mediaBucket: mediaBucket,
      mediaMime: mediaMime,
      mediaThumbPath: thumbPath,
      mediaDurationMs: durationMs,
      isSticker: isSticker,
      mediaState: mediaState,
      mediaCaption: caption,
      targetName: targetName,
      targetAvatarPath: avatarPath,
    );

Future<void> _pump(WidgetTester tester, List<ContentReport> items) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ReportsReviewScreen(
      reports: _FakeReports(items),
      chat: FakeRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

CachedMediaImage _image(WidgetTester tester) =>
    tester.widget<CachedMediaImage>(find.byType(CachedMediaImage).first);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late File png;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('qa_report_media');
    png = File('${tmp.path}/qa_media.png');
    await png.writeAsBytes(_pngBytes);
  });

  setUp(() {
    // مفيش شبكة في الاختبار: الميديا بتتحل من ملف محلي.
    MediaCache.debugResolver = (String path, String? bucket) async => png;
  });

  tearDown(() {
    MediaCache.debugResolver = null;
  });

  tearDownAll(() async {
    try {
      await tmp.delete(recursive: true);
    } catch (_) {}
  });

  group('قراءة حقول المحتوى من السيرفر', () {
    test('بلاغ صورة: النوع والمسار والباكت والمصغّرة', () {
      final ContentReport? report = ContentReport.fromJson(<String, Object?>{
        'id': 'r1',
        'target_kind': 'message',
        'reason': 'إساءة',
        'created_at': '2026-12-24T04:46:00Z',
        'message_type': 'image',
        'media_path': 'chat/c1/u1/photo.jpg',
        'media_bucket': 'chat-media',
        'media_mime': 'image/jpeg',
        'media_state': 'ok',
        'media_caption': 'شوف الصورة دي',
      });
      expect(report, isNotNull);
      expect(report!.media.kind, ReportMediaKind.image);
      expect(report.media.path, 'chat/c1/u1/photo.jpg');
      expect(report.media.bucket, 'chat-media');
      expect(report.media.caption, 'شوف الصورة دي');
    });

    test('فيديو مسجّل نوعه file والفرق في الـmime', () {
      final ContentReport? report = ContentReport.fromJson(<String, Object?>{
        'id': 'r2',
        'target_kind': 'message',
        'reason': 'إساءة',
        'created_at': '2026-12-24T04:46:00Z',
        'message_type': 'file',
        'media_path': 'chat/c1/u1/clip.mp4',
        'media_mime': 'video/mp4',
        'media_thumb_path': 'chat/c1/u1/clip_thumb.jpg',
        'media_duration_ms': 12000,
        'media_state': 'ok',
      });
      expect(report!.media.kind, ReportMediaKind.video);
      expect(report.media.thumbPath, 'chat/c1/u1/clip_thumb.jpg');
      expect(report.media.durationSeconds, 12);
    });

    test('ملصق ومسار باكته', () {
      final ContentReport? report = ContentReport.fromJson(<String, Object?>{
        'id': 'r3',
        'target_kind': 'message',
        'reason': 'إساءة',
        'created_at': '2026-12-24T04:46:00Z',
        'message_type': 'sticker',
        'media_path': 'u1/pack/s1.webp',
        'media_bucket': 'stickers',
        'is_sticker': true,
        'media_state': 'ok',
      });
      expect(report!.media.kind, ReportMediaKind.sticker);
      expect(report.media.bucket, 'stickers');
    });

    test('السيرفر لسه على patch_136: نص بس من غير كراش', () {
      final ContentReport? report = ContentReport.fromJson(<String, Object?>{
        'id': 'r4',
        'target_kind': 'message',
        'reason': 'إساءة',
        'created_at': '2026-12-24T04:46:00Z',
        'target_preview': 'كلام وحش',
      });
      expect(report!.media.kind, ReportMediaKind.text);
      expect(report.media.caption, 'كلام وحش');
    });

    test('رسالة محذوفة → المحتوى مش متاح', () {
      final ContentReport? report = ContentReport.fromJson(<String, Object?>{
        'id': 'r5',
        'target_kind': 'message',
        'reason': 'إساءة',
        'created_at': '2026-12-24T04:46:00Z',
        'message_type': 'image',
        'media_state': 'deleted',
      });
      expect(report!.media.kind, ReportMediaKind.unavailable);
      expect(report.media.reason, 'الرسالة اتحذفت');
    });
  });

  group('الشاشة بتعرض المحتوى', () {
    testWidgets('صورة: مصغّرة، والضغط بيفتحها بالحجم الكامل',
        (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          messageType: 'image',
          mediaPath: 'chat/c1/u1/photo.jpg',
          mediaBucket: 'chat-media',
          mediaMime: 'image/jpeg',
          caption: 'شوف الصورة دي',
        ),
      ]);
      expect(find.byType(CachedMediaImage), findsOneWidget);
      expect(_image(tester).path, 'chat/c1/u1/photo.jpg');
      expect(find.textContaining('شوف الصورة دي'), findsOneWidget);

      // الضغط على المصغّرة، والهدف الفعلي هو الغلاف اللي حوالينها.
      await tester.tap(find.byType(CachedMediaImage), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(MediaViewer), findsOneWidget,
          reason: 'الدوس بيفتح العارض بالحجم الكامل');
    });

    testWidgets('فيديو: مصغّرة وزرار تشغيل', (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          messageType: 'file',
          mediaPath: 'chat/c1/u1/clip.mp4',
          mediaMime: 'video/mp4',
          thumbPath: 'chat/c1/u1/clip_thumb.jpg',
          durationMs: 12000,
        ),
      ]);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.byType(CachedMediaImage), findsOneWidget);
      expect(_image(tester).path, 'chat/c1/u1/clip_thumb.jpg',
          reason: 'المعروض مصغّرة الفيديو مش الفيديو نفسه');
      expect(find.text('٠:١٢'), findsOneWidget, reason: 'مدة الفيديو');
    });

    testWidgets('صوت: زرار تشغيل والمدة', (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          messageType: 'voice',
          mediaPath: 'chat/c1/u1/voice.m4a',
          mediaMime: 'audio/mp4',
          durationMs: 7000,
        ),
      ]);
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      expect(find.text('٠:٠٧'), findsOneWidget);
      expect(find.byTooltip('تشغيل الرسالة الصوتية'), findsOneWidget);
    });

    testWidgets('ملصق: صورة الملصق من باكت الملصقات',
        (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          messageType: 'sticker',
          mediaPath: 'u1/pack/s1.webp',
          mediaBucket: 'stickers',
          isSticker: true,
        ),
      ]);
      expect(find.byType(CachedMediaImage), findsOneWidget);
      expect(_image(tester).bucket, MediaCache.stickerBucket);
    });

    testWidgets('نص: زي الأول', (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(preview: 'كلام وحش', messageType: 'text'),
      ]);
      expect(find.textContaining('كلام وحش'), findsOneWidget);
      expect(find.byType(CachedMediaImage), findsNothing);
    });

    testWidgets('محتوى مش متاح: بنقولها بصراحة مش مربع فاضي',
        (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(messageType: 'image', mediaState: 'deleted'),
      ]);
      expect(find.text('المحتوى مش متاح'), findsOneWidget);
      expect(find.text('الرسالة اتحذفت'), findsOneWidget);
      expect(find.byType(CachedMediaImage), findsNothing);
    });

    testWidgets('ميديا اتشالت من التخزين: «المحتوى مش متاح» + السبب',
        (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          messageType: 'image',
          mediaPath: 'chat/c1/u1/photo.jpg',
          mediaState: 'expired',
        ),
      ]);
      expect(find.text('المحتوى مش متاح'), findsOneWidget);
      expect(find.textContaining('اتشالت'), findsOneWidget);
    });

    testWidgets('بلاغ عن شخص: صورته واسمه', (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(
          kind: 'user',
          preview: 'خالد',
          targetName: 'خالد',
          avatarPath: 'avatar/u1/1.jpg',
        ),
      ]);
      expect(find.byType(UserAvatar), findsOneWidget);
      expect(find.text('خالد'), findsOneWidget);
    });

    testWidgets('السيرفر القديم: الشاشة بتشتغل بالقديم من غير كراش',
        (WidgetTester tester) async {
      await _pump(tester, <ContentReport>[
        _report(preview: 'كلام وحش', messageType: null, mediaState: null),
      ]);
      expect(find.textContaining('كلام وحش'), findsOneWidget);
      expect(find.byType(ReportMediaPreview), findsOneWidget);
    });
  });

  group('السيرفر', () {
    test('patch_139 بيرجّع حقول المحتوى بنفس حارس is_app_staff', () {
      final String sql =
          File('supabase/patch_139_report_media.sql').readAsStringSync();
      for (final String field in <String>[
        'message_type',
        'media_path',
        'media_bucket',
        'media_mime',
        'media_thumb_path',
        'media_duration_ms',
        'is_sticker',
        'media_state',
        'media_caption',
        'target_name',
        'target_avatar_path',
      ]) {
        expect(sql.contains(field), isTrue, reason: 'الحقل $field ناقص');
      }
      expect(sql.contains('security definer'), isTrue);
      expect(sql.contains('is_app_staff()'), isTrue,
          reason: 'نفس حارس المراجعة');
      expect(sql.contains('drop function if exists'), isTrue,
          reason: 'الـreturns table اتغيّر فلازم drop قبل create');
    });
  });
}
