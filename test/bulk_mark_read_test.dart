import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/bulk_mark_read.dart';

/// «قراءة الكل»: نداء دفعة واحد، والفشل الجماعي بيرجع للوب التدريجي.
void main() {
  test('نداء واحد لكل المحادثات: مفيش لوب', () async {
    final calls = <List<String>>[];
    final singles = <String>[];
    final done = await bulkMarkRead(
      chatIds: <String>['a', 'b', 'c'],
      seqs: <int>[3, 5, 7],
      bulk: (ids, seqs) async {
        calls.add(List<String>.of(ids));
        return true;
      },
      single: (id) async {
        singles.add(id);
        return 1;
      },
    );
    expect(done, 3);
    expect(calls, hasLength(1));
    expect(singles, isEmpty);
  });

  test('الدفعة مش منشورة (false): بيرجع للوب', () async {
    final singles = <String>[];
    final done = await bulkMarkRead(
      chatIds: <String>['a', 'b'],
      seqs: <int>[1, 2],
      bulk: (ids, seqs) async => false,
      single: (id) async {
        singles.add(id);
        return 1;
      },
    );
    expect(done, 2);
    expect(singles, <String>['a', 'b']);
  });

  test('الدفعة رمت: بيرجع للوب مش يوقف', () async {
    final singles = <String>[];
    final done = await bulkMarkRead(
      chatIds: <String>['a', 'b', 'c'],
      seqs: <int>[1, 2, 3],
      bulk: (ids, seqs) async => throw StateError('network'),
      single: (id) async {
        singles.add(id);
        return 1;
      },
    );
    expect(done, 3);
    expect(singles, hasLength(3));
  });

  test('مفيش قدرة دفعة: لوب مباشر', () async {
    final done = await bulkMarkRead(
      chatIds: <String>['a'],
      seqs: <int>[1],
      bulk: null,
      single: (id) async => 1,
    );
    expect(done, 1);
  });

  test('محادثة فشلت في اللوب ما توقفش الباقي', () async {
    final done = await bulkMarkRead(
      chatIds: <String>['a', 'b', 'c'],
      seqs: <int>[1, 2, 3],
      bulk: null,
      single: (id) async {
        if (id == 'b') throw StateError('boom');
        return 1;
      },
    );
    expect(done, 2);
  });

  test('صفر من السيرفر مش نجاح', () async {
    final done = await bulkMarkRead(
      chatIds: <String>['a', 'b'],
      seqs: <int>[1, 2],
      bulk: null,
      single: (id) async => 0,
    );
    expect(done, 0);
  });

  test('«قراءة الكل» متوصّلة بالدفعة مش بلوب مباشر', () {
    final String src =
        File('lib/features/chats/chat_list_screen.dart').readAsStringSync();
    final int at = src.indexOf('Future<void> _markAllRead() async {');
    expect(at, greaterThan(0));
    final String block = src.substring(at, at + 2000);
    expect(block.contains('bulkMarkRead('), isTrue,
        reason: 'لازم تروح للدفعة الأول');
    expect(block.contains('for (final chat in list)'), isFalse,
        reason: 'اللوب القديم اتشال من المسار ده');
  });

  test('قايمة فاضية: مفيش أي نداء', () async {
    var called = 0;
    final done = await bulkMarkRead(
      chatIds: <String>[],
      seqs: <int>[],
      bulk: (ids, seqs) async {
        called++;
        return true;
      },
      single: (id) async {
        called++;
        return 1;
      },
    );
    expect(done, 0);
    expect(called, 0);
  });
}
