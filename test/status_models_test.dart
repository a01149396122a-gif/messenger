import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/status.dart';
import 'package:messenger/data/status_media.dart';
import 'package:messenger/data/supabase_status_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:messenger/features/status/status_tokens.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);

  group('buildStatusGroups', () {
    test('بيشيل المنتهي ويسيب الشغال', () {
      final items = <StatusItem>[
        fakeTextStatus(
            id: 'a1',
            userId: 'a',
            createdAt: now.subtract(const Duration(hours: 1))),
        // انتهت من ساعة
        fakeTextStatus(
          id: 'a2',
          userId: 'a',
          createdAt: now.subtract(const Duration(hours: 25)),
        ),
      ];

      final built = buildStatusGroups(
        items: items,
        authors: {'a': fakeAuthor('a', 'أحمد')},
        mySeenIds: <String>{},
        meId: 'me',
        now: now,
      );

      expect(built.others, hasLength(1));
      expect(built.others.first.items.map((e) => e.id), <String>['a1']);
    });

    test('حالاتي في مجموعة لوحدها ومش بتتحسب غير مقروءة', () {
      final built = buildStatusGroups(
        items: <StatusItem>[
          fakeTextStatus(id: 'm1', userId: 'me', createdAt: now),
          fakeTextStatus(id: 'b1', userId: 'b', createdAt: now),
        ],
        authors: {'me': fakeAuthor('me', 'أنا'), 'b': fakeAuthor('b', 'ب')},
        mySeenIds: <String>{},
        meId: 'me',
        now: now,
      );

      expect(built.mine, isNotNull);
      expect(built.mine!.author.displayName, 'أنا');
      expect(built.others.map((g) => g.author.id), <String>['b']);
    });

    test('الترتيب: غير المقروء الأول، وبعدين الأحدث', () {
      final built = buildStatusGroups(
        items: <StatusItem>[
          // مقروء، أحدث
          fakeTextStatus(
              id: 'x1',
              userId: 'x',
              createdAt: now.subtract(const Duration(minutes: 5))),
          // غير مقروء، أقدم
          fakeTextStatus(
              id: 'y1',
              userId: 'y',
              createdAt: now.subtract(const Duration(hours: 3))),
          // غير مقروء، أحدث من y
          fakeTextStatus(
              id: 'z1',
              userId: 'z',
              createdAt: now.subtract(const Duration(hours: 2))),
        ],
        authors: {
          'x': fakeAuthor('x', 'س'),
          'y': fakeAuthor('y', 'ص'),
          'z': fakeAuthor('z', 'ع'),
        },
        mySeenIds: <String>{'x1'},
        meId: 'me',
        now: now,
      );

      expect(
        built.others.map((g) => g.author.id).toList(),
        <String>['z', 'y', 'x'],
      );
      expect(built.others.first.hasUnseen, isTrue);
      expect(built.others.last.hasUnseen, isFalse);
    });

    test('حالات الشخص الواحد بترتيب زمني من الأقدم للأحدث', () {
      final built = buildStatusGroups(
        items: <StatusItem>[
          fakeTextStatus(
              id: 'b2',
              userId: 'b',
              createdAt: now.subtract(const Duration(minutes: 10))),
          fakeTextStatus(
              id: 'b1',
              userId: 'b',
              createdAt: now.subtract(const Duration(minutes: 40))),
        ],
        authors: {'b': fakeAuthor('b', 'ب')},
        mySeenIds: <String>{'b1'},
        meId: 'me',
        now: now,
      );

      final group = built.others.single;
      expect(group.items.map((e) => e.id), <String>['b1', 'b2']);
      expect(group.unseenCount, 1);
      expect(group.firstUnseen?.id, 'b2');
    });

    test('مشاهدة حالة واحدة بتخلي الباقي غير مقروء', () {
      final built = buildStatusGroups(
        items: <StatusItem>[
          fakeTextStatus(
              id: 'b1',
              userId: 'b',
              createdAt: now.subtract(const Duration(minutes: 30))),
          fakeTextStatus(
              id: 'b2',
              userId: 'b',
              createdAt: now.subtract(const Duration(minutes: 20))),
          fakeTextStatus(
              id: 'b3',
              userId: 'b',
              createdAt: now.subtract(const Duration(minutes: 10))),
        ],
        authors: {'b': fakeAuthor('b', 'ب')},
        mySeenIds: <String>{'b1'},
        meId: 'me',
        now: now,
      );

      expect(built.others.single.unseenCount, 2);
      expect(built.others.single.firstUnseen?.id, 'b2');
    });

    test('صاحب مش موجود في البروفايل بيتعرض باسم افتراضي مش بيتكسر', () {
      final built = buildStatusGroups(
        items: <StatusItem>[
          fakeTextStatus(id: 'q1', userId: 'q', createdAt: now)
        ],
        authors: const <String, StatusAuthor>{},
        mySeenIds: <String>{},
        meId: 'me',
        now: now,
      );

      expect(built.others.single.author.id, 'q');
      expect(built.others.single.author.initial, 'q');
    });
  });

  group('StatusItem', () {
    test('من صف الداتابيز: النص والتعليق والحالة', () {
      final item = StatusItem.fromMap(<String, dynamic>{
        'id': 's1',
        'user_id': 'u1',
        'kind': 'image',
        'caption': 'تعليق',
        'media_path': 'status/u1/x.webp',
        'created_at': '2026-12-20T10:00:00Z',
        'expires_at': '2026-12-21T10:00:00Z',
      });

      expect(item.isImage, isTrue);
      expect(item.displayText, 'تعليق');
      expect(item.mediaPath, 'status/u1/x.webp');
      expect(item.expiresAt.isAfter(item.createdAt), isTrue);
    });

    test('isExpiredAt وremainingAt بيحسبوا من الوقت اللي بيدخل', () {
      final item = fakeTextStatus(
        id: 's1',
        userId: 'u1',
        createdAt: now.subtract(const Duration(hours: 20)),
      );

      expect(item.isExpiredAt(now), isFalse);
      expect(item.remainingAt(now), const Duration(hours: 4));
      expect(item.isExpiredAt(now.add(const Duration(hours: 4))), isTrue);
      expect(
        item.remainingAt(now.add(const Duration(days: 2))),
        Duration.zero,
      );
    });

    test('لون صورة الحالة ثابت من الاسم ومش عشوائي', () {
      expect(statusAvatarColorValue('باسم'), statusAvatarColorValue('باسم'));
      expect(statusAvatarPalette, contains(statusAvatarColorValue('')));
      // أسماء مختلفة بتدي ألوان مختلفة على الأقل في الغالب مش كلها لون واحد.
      final colors = <int>{
        for (final name in <String>[
          'باسم',
          'كريم',
          'مصطفى',
          'سارة',
          'نور',
          'أحمد'
        ])
          statusAvatarColorValue(name),
      };
      expect(colors.length, greaterThan(2));
      // كل الألوان معتمة كفاية إن النص الأبيض يبان عليها.
      for (final value in statusAvatarPalette) {
        expect(value >> 24, 0xFF);
      }
    });

    test('الوقت بالساعة مش نسبي', () {
      expect(statusClockLabel(DateTime(2026, 12, 20, 21, 42)), '9:42 م');
      expect(statusClockLabel(DateTime(2026, 12, 20, 9, 5)), '9:05 ص');
      expect(statusClockLabel(DateTime(2026, 12, 20, 0, 30)), '12:30 ص');
      expect(statusClockLabel(DateTime(2026, 12, 20, 12, 0)), '12:00 م');
    });

    test('عمر الحالة بالعربي', () {
      expect(statusAgeLabel(now.subtract(const Duration(seconds: 20)), now),
          'الآن');
      expect(statusAgeLabel(now.subtract(const Duration(minutes: 12)), now),
          'قبل 12 د');
      expect(statusAgeLabel(now.subtract(const Duration(hours: 3)), now),
          'قبل 3 س');
    });
  });

  group('statusViewersLabel', () {
    test('مفرد وتثنية وجمع على الصح', () {
      expect(statusViewersLabel(1), 'مشاهد واحد');
      expect(statusViewersLabel(2), 'مشاهدان');
      expect(statusViewersLabel(3), '3 مشاهدين');
      expect(statusViewersLabel(10), '10 مشاهدين');
      expect(statusViewersLabel(11), '11 مشاهد');
      expect(statusViewersLabel(240), '240 مشاهد');
      expect(statusViewersLabel(0), 'لا مشاهدات بعد');
      expect(statusViewersLabel(null), 'المشاهدون');
    });
  });

  group('isUndefinedColumnError', () {
    test('42703 و PGRST204 بس', () {
      expect(
        isUndefinedColumnError(
          const PostgrestException(
              message: 'column media_type does not exist', code: '42703'),
        ),
        isTrue,
      );
      expect(
        isUndefinedColumnError(
          const PostgrestException(message: 'schema cache', code: 'PGRST204'),
        ),
        isTrue,
      );
      expect(
        isUndefinedColumnError(
          const PostgrestException(message: 'permission denied', code: '42501'),
        ),
        isFalse,
      );
      expect(isUndefinedColumnError(StateError('boom')), isFalse);
    });
  });

  group('isVideoFile', () {
    test('بيصنّف من الامتداد والنوع المعلن', () {
      expect(isVideoFile('qa-status-4s.mp4'), isTrue);
      expect(isVideoFile('clip.WEBM'), isTrue);
      expect(isVideoFile('x.mov'), isTrue);
      expect(isVideoFile('photo.jpg'), isFalse);
      expect(isVideoFile('x.png'), isFalse);
      expect(isVideoFile('noext'), isFalse);
      // النوع المعلن بيكسب لو موجود.
      expect(isVideoFile('weird', declared: 'video/mp4'), isTrue);
      expect(isVideoFile('weird', declared: 'image/png'), isFalse);
      // ملف mp4 جاي من مسار الصور بنوع غلط: الامتداد بيكسب.
      expect(isVideoFile('qa.mp4', declared: 'image/jpeg'), isTrue);
    });
  });

  group('mediaMimeFor', () {
    test('الامتداد بيكسب لو مفيش نوع معلن', () {
      expect(mediaMimeFor(name: 'clip.webm', video: true), 'video/webm');
      expect(mediaMimeFor(name: 'clip.MP4', video: true), 'video/mp4');
      expect(mediaMimeFor(name: 'clip.mov', video: true), 'video/quicktime');
      expect(mediaMimeFor(name: 'photo.PNG', video: false), 'image/png');
    });

    test('النوع اللي جاي من المتصفح بيكسب على الامتداد', () {
      expect(
        mediaMimeFor(name: 'clip.webm', declared: 'video/webm', video: true),
        'video/webm',
      );
      expect(
        mediaMimeFor(name: 'x.bin', declared: 'IMAGE/WEBP', video: false),
        'image/webp',
      );
    });

    test('امتداد مجهول بيرجع النوع الافتراضي', () {
      expect(mediaMimeFor(name: 'blob', video: true), 'video/mp4');
      expect(mediaMimeFor(name: 'blob', video: false), 'image/jpeg');
    });
  });
}
