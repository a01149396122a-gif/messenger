// عطل: ٢٤٨ catch صامت — الشاشة تفضل على سبينر أو تقول «مفيش حاجة» وهي
// فشلت، والمستخدم مايعرفش السبب ولا يجرّب تاني.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

import 'package:messenger/core/errors/app_failure.dart';
import 'package:messenger/data/request_timeout.dart';

void main() {
  test('المهلة: نوع timeout ورسالة «الشبكة بطيئة»', () {
    final failure = AppFailure.from(
      const RequestTimeout('GET', '/rest/v1/chats', Duration(seconds: 20)),
    );
    expect(failure.kind, FailureKind.timeout);
    expect(failure.message, contains('الشبكة بطيئة'));
  });

  test('مفيش نت: نوع offline', () {
    final failure = AppFailure.from(const SocketException('no route'));
    expect(failure.kind, FailureKind.offline);
    expect(failure.message, contains('مفيش نت'));
  });

  test('صلاحيات: الكود التقني في detail بس', () {
    final failure = AppFailure.from(
      PostgrestException(message: 'permission denied', code: '42501'),
    );
    expect(failure.kind, FailureKind.permission);
    expect(failure.message, 'مش مسموح بالعملية دي.');
    expect(failure.message, isNot(contains('42501')));
    expect(failure.detail, '42501');
  });

  test('مش موجود: PGRST116', () {
    expect(
      AppFailure.from(PostgrestException(message: 'no rows', code: 'PGRST116'))
          .kind,
      FailureKind.notFound,
    );
  });

  test('موجود بالفعل: أكواد 23xxx', () {
    expect(
      AppFailure.from(PostgrestException(message: 'dup', code: '23505')).kind,
      FailureKind.conflict,
    );
  });

  test('خطأ غير معروف: رسالة عامة والتفصيل للّوج', () {
    final failure = AppFailure.from(StateError('boom'));
    expect(failure.kind, FailureKind.unknown);
    expect(failure.message, 'حصل خطأ — جرّب تاني.');
    expect(failure.detail, contains('boom'));
  });

  test('guard بترجّع الفشل بدل ما ترميه', () async {
    final result = await guard<int>(
      () async => throw const SocketException('down'),
      stage: 'test.load',
    );
    expect(result.ok, isFalse);
    expect(result.value, isNull);
    expect(result.failure!.kind, FailureKind.offline);
  });

  test('guard في النجاح بترجّع القيمة زي ما هي', () async {
    final result = await guard<int>(() async => 7, stage: 'test.load');
    expect(result.ok, isTrue);
    expect(result.value, 7);
    expect(result.failure, isNull);
  });

  test('كل الأنواع ليها رسالة عربية مش فاضية', () {
    for (final kind in FailureKind.values) {
      final failure = switch (kind) {
        FailureKind.offline => AppFailure.from(const SocketException('x')),
        FailureKind.timeout =>
          AppFailure.from(const RequestTimeout('GET', '/x', Duration(seconds: 1))),
        FailureKind.permission =>
          AppFailure.from(PostgrestException(message: 'p', code: '42501')),
        FailureKind.notFound =>
          AppFailure.from(PostgrestException(message: 'n', code: 'PGRST116')),
        FailureKind.conflict =>
          AppFailure.from(PostgrestException(message: 'c', code: '23505')),
        FailureKind.server =>
          AppFailure.from(PostgrestException(message: 's', code: 'XX000')),
        FailureKind.unknown => AppFailure.from(StateError('u')),
      };
      expect(failure.kind, kind);
      expect(failure.message.trim(), isNotEmpty);
    }
  });
}
