// قارئ `app_remote_config`: شكل الصف، الكاش المحلي، والفشل الهادي.
//
// flutter test test/remote_config_service_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/remote_config_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('الصف بيتقري: الصيانة ورسالتها ورقم الدعم ورقم النسخة', () async {
    final RemoteConfig? config = RemoteConfig.fromRow(<String, Object?>{
      'config_version': 9,
      'payload': <String, Object?>{
        'maintenance': <String, Object?>{
          'enabled': true,
          'message_ar': 'صيانة قصيرة',
        },
        'branding': <String, Object?>{'support_whatsapp': '+201000000000'},
      },
    });

    expect(config, isNotNull);
    expect(config!.version, 9);
    expect(config.maintenanceEnabled, isTrue);
    expect(config.maintenanceMessage, 'صيانة قصيرة');
    expect(config.supportWhatsapp, '+201000000000');
    expect(config.fromServer, isFalse, reason: 'القراءة دي من الكاش مش من السيرفر');
  });

  test('قسم ناقص أو حمولة مش كائن: افتراضي آمن مش كراش', () async {
    final RemoteConfig? sparse = RemoteConfig.fromRow(<String, Object?>{
      'payload': <String, Object?>{},
    });
    expect(sparse, isNotNull);
    expect(sparse!.maintenanceEnabled, isFalse, reason: 'المجهول = مفيش صيانة');
    expect(sparse.maintenanceMessage, isEmpty);
    expect(sparse.supportWhatsapp, isEmpty);
    expect(sparse.version, 0);

    expect(
      RemoteConfig.fromRow(<String, Object?>{'payload': 'مش كائن'}),
      isNull,
      reason: 'صف مش بالشكل المتوقع = فشل قراءة',
    );
  });

  test('قراءة واحدة في الجلسة، والنتيجة بتتكاش برقم نسختها', () async {
    int calls = 0;
    final RemoteConfigService service = RemoteConfigService(
      // فحص المالك لازم يتحقن كمان: من غير حقن بينده `Supabase.instance`،
      // وده مش initialized في التست — فالخدمة كانت بتقع وترجع للكاش،
      // والكاش ما بيتكتبش. (الحقن موجود في الكود أصلاً؛ التست مكانش بيستخدمه.)
      ownerLoader: () async => false,
      rowLoader: () async {
        calls++;
        return <String, Object?>{
          'config_version': 7,
          'payload': <String, Object?>{
            'maintenance': <String, Object?>{'enabled': false},
            'branding': <String, Object?>{'support_whatsapp': '+20111'},
          },
        };
      },
    );

    final RemoteConfig? first = await service.load();
    expect(first?.supportWhatsapp, '+20111');
    expect(first?.fromServer, isTrue);

    final RemoteConfig? second = await service.load();
    expect(second?.version, 7);
    expect(calls, 1, reason: 'التطبيق بيقرا الصف مرة واحدة مش كل شاشة');

    // الكاش بيتكتب بـ`unawaited` في الكود (القراءة مش بتستنّى القرص —
    // ده مقصود: الإقلاع مايتعلّقش بكتابة كاش). فالتست مايقدرش يقرا
    // `prefs` في نفس اللحظة ويستنى القيمة موجودة؛ بيستنى الكتابة تخلص.
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    int? cachedVersion;
    String? cachedPayload;
    for (int i = 0; i < 50 && cachedPayload == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      cachedVersion = prefs.getInt(RemoteConfigService.cacheVersionKey);
      cachedPayload = prefs.getString(RemoteConfigService.cachePayloadKey);
    }
    expect(cachedVersion, 7);
    expect(cachedPayload, isNotNull,
        reason: 'الكاش ماتكتبش خالص — الكتابة نفسها باظت مش التست استعجل');
  });

  test('فشل القراءة بيرجع آخر قيمة متكاشة (fail-open)', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      RemoteConfigService.cacheVersionKey: 4,
      RemoteConfigService.cachePayloadKey: jsonEncode(<String, Object?>{
        'maintenance': <String, Object?>{
          'enabled': true,
          'message_ar': 'صيانة',
        },
        'branding': <String, Object?>{'support_whatsapp': '+20222'},
      }),
    });
    final RemoteConfigService service = RemoteConfigService(
      rowLoader: () async => throw StateError('مفيش نت'),
    );

    final RemoteConfig? cached = await service.load();
    expect(cached, isNotNull);
    expect(cached!.version, 4);
    expect(cached.maintenanceEnabled, isTrue);
    expect(cached.supportWhatsapp, '+20222');
    expect(cached.fromServer, isFalse,
        reason: 'قيمة قديمة مش دليل على إن الصيانة شغالة دلوقتي');
  });

  test('مفيش كاش ومفيش قراءة: null (التطبيق بيكمل عادي)', () async {
    final RemoteConfigService service = RemoteConfigService(
      rowLoader: () async => null,
    );
    expect(await service.load(), isNull);
  });

  test('فحص المالك: true/false، والفشل بيرجع «مش عارفين»', () async {
    expect(
      await RemoteConfigService(ownerLoader: () async => true).isOwner(),
      isTrue,
    );
    expect(
      await RemoteConfigService(ownerLoader: () async => false).isOwner(),
      isFalse,
    );
    expect(
      await RemoteConfigService(
        ownerLoader: () async => throw StateError('مفيش جلسة'),
      ).isOwner(),
      isNull,
      reason: 'الشك مش سبب قفل',
    );
  });
}
