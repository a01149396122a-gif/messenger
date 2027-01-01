// انحدار: فشل جلب أسماء المشاهدين في الحالة كان `catch (_) {}`، فخطأ RLS أو
// ترحيل لسه ما اتطبقش كان بيوصل لشاشة المشاهدين كأن المشاهدين من غير أسماء.
//
// الفحص على مستوى الريبو بمُزوّد HTTP مزيّف: `status_views` بترجّع صف واحد،
// و`profiles_public` بترجّع 403 بنفس شكل خطأ PostgREST. المفروض `viewers()`
// تكمّل بأسماء فاضية، والتصنيف `status.viewerNames` يتسجل مرة واحدة في
// الجلسة. وانقطاع الشبكة ما يسجّلش تقرير أصلًا.
//
// وفيه فحص تاني مقصود: نص الخطأ فيه علامة صناعية، والعلامة دي ما توصلش
// للتشخيص — اللي بيوصل تصنيف مغلق من `failureKindOf` بس.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:messenger/core/errors/failure_kind.dart';
import 'package:messenger/core/errors/safe_call.dart';
import 'package:messenger/data/supabase_status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _url = 'http://127.0.0.1:54321';
const String _key = 'test-anon-key';

/// علامة صناعية: لو ظهرت في أي سطر تشخيص يبقى محتوى الخطأ بيتسرب.
const String _marker = 'MARKER-9f3a-never-report';

http.Response _json(Object body, int status, http.Request request) =>
    http.Response(
      jsonEncode(body),
      status,
      request: request,
      headers: <String, String>{'content-type': 'application/json'},
    );

http.Response _oneViewer(http.Request request) => _json(
      <Map<String, Object?>>[
        <String, Object?>{
          'viewer_id': 'user-1',
          'viewed_at': '2026-12-20T10:30:00Z',
        },
      ],
      200,
      request,
    );

SupabaseStatusRepository _repo(MockClient client) => SupabaseStatusRepository(
      client: SupabaseClient(_url, _key, httpClient: client),
    );

/// سطر التشخيص بتاع التصنيف [stage] من اللي اتطبع في الكونسول.
String _reportedLine(List<String> printed, String stage) => printed
    .firstWhere((String l) => l.contains('[$stage]'), orElse: () => '');

/// بيمسك اللي `recordOncePerSession` بيطبعوه في الديبج — وده نفس كائن
/// الخطأ اللي بيتبعت لـ`CrashReporting.record`.
List<String> _captureDebugPrint() {
  final List<String> printed = <String>[];
  final DebugPrintCallback original = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) printed.add(message);
  };
  addTearDown(() => debugPrint = original);
  return printed;
}

/// `TypeError` حقيقي من تحويل غلط — مش سهل يتعمل بالكونستراكتور.
TypeError _aTypeError() {
  try {
    const Object? value = null;
    // ignore: unnecessary_cast
    value as String;
  } on TypeError catch (error) {
    return error;
  }
  throw StateError('unreachable');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(resetOncePerSession);

  group('تصنيف الفشل', () {
    test('بيرجع دايمًا من القائمة المغلقة، ومن غير أي حرف من الخطأ', () {
      final List<Object> errors = <Object>[
        const PostgrestException(message: _marker, code: '42501'),
        const PostgrestException(
            message: _marker, code: '42P01', details: _marker),
        const PostgrestException(message: _marker, code: '08006'),
        const PostgrestException(message: _marker, code: 'ZZ999'),
        const PostgrestException(message: _marker),
        StateError(_marker),
        _aTypeError(),
        const FormatException(_marker),
        Exception(_marker),
      ];
      for (final Object error in errors) {
        final String kind = failureKindOf(error);
        expect(kFailureKinds, contains(kind),
            reason: 'التصنيف لازم يكون من القائمة المغلقة: $kind');
        expect(kind, isNot(contains(_marker)),
            reason: 'مفيش نص من الخطأ في التصنيف');
      }
    });

    test('التصنيفات المحددة', () {
      expect(failureKindOf(const PostgrestException(message: 'x', code: '42501')),
          'permission');
      expect(failureKindOf(const PostgrestException(message: 'x', code: 'PGRST301')),
          'permission');
      expect(failureKindOf(const PostgrestException(message: 'x', code: '42P01')),
          'schema');
      expect(failureKindOf(const PostgrestException(message: 'x', code: '08006')),
          'transient');
      expect(failureKindOf(const PostgrestException(message: 'x', code: 'ZZ999')),
          'postgrest');
      expect(failureKindOf(const PostgrestException(message: 'x')), 'postgrest');
      expect(failureKindOf(StateError('x')), 'type');
      expect(failureKindOf(_aTypeError()), 'type');
      expect(failureKindOf(const FormatException('x')), 'format');
      expect(failureKindOf(Exception('x')), 'other');
    });
  });

  group('فشل أسماء المشاهدين', () {
    test('رفض RLS بيتسجل كتصنيف، والأسماء تفضل فاضية', () async {
      final List<String> printed = _captureDebugPrint();
      final SupabaseStatusRepository repo = _repo(
        MockClient((http.Request request) async {
          if (request.url.path.endsWith('/status_views')) {
            return _oneViewer(request);
          }
          return _json(
            <String, Object?>{
              'message': 'permission denied for table profiles_public $_marker',
              'code': '42501',
              'details': _marker,
            },
            403,
            request,
          );
        }),
      );

      final List<StatusViewer> viewers = await repo.viewers('status-1');

      expect(viewers, hasLength(1));
      expect(viewers.single.userId, 'user-1');
      expect(viewers.single.displayName, '');
      expect(reportedThisSession('status.viewerNames'), isTrue,
          reason: 'فشل الأسماء لازم يبان في التشخيص بدل ما يبان «مفيش أسماء»');

      // اللي وصل للتشخيص تصنيف مغلق: لا العلامة، ولا نص السيرفر، ولا stack.
      final String line = _reportedLine(printed, 'status.viewerNames');
      expect(line, contains('permission'));
      expect(line, isNot(contains(_marker)));
      expect(line, isNot(contains('profiles_public')));
    });

    test('انقطاع الشبكة ما بيسجّلش تقرير', () async {
      final List<String> printed = _captureDebugPrint();
      final SupabaseStatusRepository repo = _repo(
        MockClient((http.Request request) async {
          if (request.url.path.endsWith('/status_views')) {
            return _oneViewer(request);
          }
          throw const SocketException('no route');
        }),
      );

      final List<StatusViewer> viewers = await repo.viewers('status-1');

      expect(viewers.single.displayName, '');
      expect(reportedThisSession('status.viewerNames'), isFalse,
          reason: 'انقطاع النت مش عطل يستاهل تقرير');
      expect(_reportedLine(printed, 'status.viewerNames'), isEmpty);
    });
  });
}
