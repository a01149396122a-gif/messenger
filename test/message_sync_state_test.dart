import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_sync_state.dart';
import 'package:messenger/domain/models/message.dart';

ChatMessage msg(
  int seq, {
  String content = 'نص',
  int? revision,
  DateTime? deletedAt,
}) =>
    ChatMessage(
      id: 'm$seq',
      chatId: 'c1',
      seq: seq,
      senderId: 'u1',
      content: content,
      createdAt: DateTime(2026, 12, 20).add(Duration(seconds: seq)),
      revision: revision ?? seq,
      deletedAt: deletedAt,
    );

void main() {
  group('مؤشر الاتصال (cursor)', () {
    test('الصفحة الأولى بتحط المؤشر على آخر seq', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2), msg(3)]);
      expect(state.cursor, 3);
      expect(state.length, 3);
    });

    test('إشارة لرسالة بعيدة ما بتقفزش المؤشر وتسيب فجوة', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2), msg(3)]);

      // إشارة وصلت لرسالة 5000 واحنا لسه على 3
      state.applySingle(msg(5000));

      expect(state.cursor, 3, reason: 'الفجوة 4..4999 لسه مفتوحة');
      expect(state.maxSeq, 5000, reason: 'الرسالة نفسها بقت في المخزن');
      expect(state.length, 4);
    });

    test('المؤشر بيتقدّم على الرسايل المتصلة بس، بالترتيب', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2), msg(3)]);

      state.applySingle(msg(5));
      expect(state.cursor, 3, reason: '4 لسه ناقصة');

      state.applySingle(msg(4));
      expect(state.cursor, 5, reason: 'لما 4 وصلت، 4 و 5 بيفتحوا الاتصال');
    });

    test('بيسد فجوة كبيرة على مراحل من غير ما يضيع حاجة', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2)]);
      state.applySingle(msg(4));
      state.applySingle(msg(6));
      expect(state.cursor, 2);
      state.applySingle(msg(3));
      expect(state.cursor, 4);
      state.applySingle(msg(5));
      expect(state.cursor, 6);
    });

    test('afterSeq بيبدأ منه المؤشر من غير ما يقفز', () {
      // الشاشة فتحت والكاش فيه لحد 100: أول رسالة جديدة هي 101
      final state = MessageSyncState(afterSeq: 100);
      state.applySingle(msg(101));
      expect(state.cursor, 101);
    });

    test('upsert ما بيحركش المؤشر (إعادة قراءة آخر الرسايل)', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2), msg(3)]);
      state.upsert(msg(9));
      expect(state.cursor, 3);
      expect(state.maxSeq, 9);
    });
  });

  group('مؤشر التغييرات (revCursor)', () {
    test('التعديل بيوصل بنصه الجديد والمؤشر بيتقدّم', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1, revision: 10), msg(2, revision: 11)]);

      state.applyChanges([msg(2, content: 'بعد التعديل', revision: 40)]);

      expect(state.at(2)!.content, 'بعد التعديل');
      expect(state.revCursor, 40);
      expect(state.length, 2, reason: 'التعديل مش رسالة جديدة');
    });

    test('الحذف الناعم بيوصل كحذف مش كرسالة ناقصة', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1, revision: 10), msg(2, revision: 11)]);

      state.applyChanges([
        msg(2, content: '', revision: 12, deletedAt: DateTime(2026, 12, 20, 12)),
      ]);

      expect(state.at(2)!.isDeleted, isTrue);
      expect(state.revCursor, 12);
    });

    test('الـ revCursor ما بيرجعش لورا لو وصلت مراجعة أقدم', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1, revision: 50)]);
      state.applyChanges([msg(2, revision: 10)]);
      expect(state.revCursor, 50);
    });

    test('صفحة التغييرات ما بتقفزش المؤشر (الفجوة تفضل مفتوحة)', () {
      // صفحة الـ revision ممكن تجيب تعديلات لرسايل قديمة أو تبدأ من نص
      // المحادثة؛ لو حرّكت المؤشر كانت أول صفحة هتعلّم الشات "متزامن"
      // وتضيّع أي فجوة حقيقية.
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2), msg(3)]);
      state.applyChanges([msg(10, revision: 99)]);
      expect(state.cursor, 3);
      expect(state.maxSeq, 10);
    });

    test('صفحة التغييرات بتقدّم المؤشر على الرسايل المتصلة', () {
      final state = MessageSyncState();
      state.seedInitial([msg(1), msg(2)]);
      state.applyChanges([msg(3, revision: 90), msg(4, revision: 91)]);
      expect(state.cursor, 4);
    });

    test('afterRevision بيبدأ منه الـ revCursor بدل الصفر', () {
      // الشات المتخزّن بيفتح بـ revision محفوظ: مفيش سحب من الأول.
      final state = MessageSyncState(afterSeq: 100, afterRevision: 500);
      expect(state.revCursor, 500);
      state.applyChanges([msg(101, revision: 501)]);
      expect(state.revCursor, 501);
    });
  });

  group('المخزن', () {
    test('trim بيسيب أحدث رسايل وبيرمي الأقدم', () {
      final state = MessageSyncState(capacity: 3);
      state.seedInitial([msg(1), msg(2), msg(3), msg(4), msg(5)]);
      state.trim();

      expect(state.length, 3);
      expect(state.at(1), isNull);
      expect(state.at(2), isNull);
      expect(state.at(5), isNotNull);
    });

    test('الترتيب دايماً بالـ seq مهما كان ترتيب الوصول', () {
      final state = MessageSyncState();
      state.applySingle(msg(3));
      state.applySingle(msg(1));
      state.applySingle(msg(2));

      expect(state.ordered.map((m) => m.seq).toList(), [1, 2, 3]);
    });
  });
}
