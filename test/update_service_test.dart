import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:messenger/data/app_config_service.dart';
import 'package:messenger/data/app_update.dart';
import 'package:messenger/data/update_service.dart';

AppConfig _config({
  int latest = 150,
  int min = 1,
  String url = 'https://github.com/o/r/releases/download/v1/app.apk',
  int? size,
  String? sha,
}) =>
    AppConfig(
      minSupportedBuild: min,
      latestBuild: latest,
      downloadUrl: url,
      releaseNotes: 'إصلاحات',
      sizeBytes: size,
      sha256: sha,
    );

void main() {
  test('أعمدة app_config بتكفي من غير أي طلب شبكة', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('', 500);
    });
    final service = UpdateService(
      httpClient: client,
      buildLoader: () async => 149,
      configLoader: () async => _config(size: 1234, sha: 'a' * 64),
    );

    final check = await service.check();
    expect(check.hasUpdate, isTrue);
    expect(check.update!.verification.source, UpdateVerificationSource.config);
    expect(check.update!.verification.sizeBytes, 1234);
    expect(check.blocking, isFalse);
    expect(calls, 0);
  });

  test('من غير أعمدة: بياخد البصمة والحجم من أصل الإصدار على GitHub', () async {
    final client = MockClient((request) async {
      expect(request.url.host, 'api.github.com');
      expect(request.url.path, '/repos/o/r/releases/tags/v1');
      return http.Response(
        jsonEncode(<String, dynamic>{
          'assets': <Map<String, dynamic>>[
            <String, dynamic>{
              'name': 'app.apk',
              'size': 47065212,
              'digest': 'sha256:ABCDEF${'0' * 58}',
            },
          ],
        }),
        200,
      );
    });
    final service = UpdateService(
      httpClient: client,
      buildLoader: () async => 100,
      configLoader: () async => _config(),
    );

    final check = await service.check();
    expect(check.update!.verification.source, UpdateVerificationSource.github);
    expect(check.update!.verification.sizeBytes, 47065212);
    expect(check.update!.verification.sha256, 'abcdef${'0' * 58}');
  });

  test('لو GitHub مقدرش، بيجرّب manifest.json جنب الـAPK', () async {
    final client = MockClient((request) async {
      if (request.url.host == 'api.github.com') {
        return http.Response('rate limited', 403);
      }
      expect(request.url.path, endsWith('/manifest.json'));
      return http.Response(
        jsonEncode(<String, dynamic>{'size': 999, 'sha256': 'b' * 64}),
        200,
      );
    });
    final service = UpdateService(
      httpClient: client,
      buildLoader: () async => 100,
      configLoader: () async => _config(),
    );

    final check = await service.check();
    expect(check.update!.verification.source, UpdateVerificationSource.manifest);
    expect(check.update!.verification.sizeBytes, 999);
  });

  test('من غير أي مصدر تحقق: بنقول للمستخدم بدل ما ننزّل أعمى', () async {
    final client = MockClient((request) async => http.Response('nope', 404));
    final service = UpdateService(
      httpClient: client,
      buildLoader: () async => 100,
      configLoader: () async => _config(url: 'https://example.com/app.apk'),
    );

    final check = await service.check();
    expect(check.update, isNotNull);
    expect(check.update!.verification.usable, isFalse);
    expect(check.verificationError, isNotNull);
  });

  test('حجم من غير بصمة مبيسمحش بالتنزيل', () async {
    final client = MockClient((request) async => http.Response('nope', 404));
    final service = UpdateService(
      httpClient: client,
      buildLoader: () async => 100,
      configLoader: () async => _config(url: 'https://example.com/app.apk', size: 1234),
    );

    final check = await service.check();
    expect(check.update, isNotNull);
    expect(check.update!.verifiable, isFalse);
    expect(check.verificationError, isNotNull,
        reason: 'الحجم لوحده مش تحقق — مفيش تنزيل من غير بصمة');
  });

  test('نسخة أقل من min_supported تبقى إجبارية', () async {
    final service = UpdateService(
      httpClient: MockClient((request) async => http.Response('', 500)),
      buildLoader: () async => 5,
      configLoader: () async => _config(min: 50, size: 10, sha: 'c' * 64),
    );

    final check = await service.check();
    expect(check.blocking, isTrue);
  });

  test('لو مفيش نسخة أحدث مفيش تحديث', () async {
    final service = UpdateService(
      httpClient: MockClient((request) async => http.Response('', 500)),
      buildLoader: () async => 150,
      configLoader: () async => _config(latest: 150),
    );

    final check = await service.check();
    expect(check.hasUpdate, isFalse);
  });
}
