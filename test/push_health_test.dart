import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/push_health.dart';
import 'package:messenger/data/push_health_ledger.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مسار الإشعار الخمس طبقات: الحالة اللي بتتعرض لازم تكون حقيقية.
///
/// العيب اللي التست ده بيقفله: شاشة تشخيص بتقول «تمام» في طبقة مالهاش أي
/// دليل. كل حالة هنا مربوطة بقراءة حقيقية، والغياب = «مش مقاس» مش «تمام».
void main() {
  PushLayerState stateOf(List<PushLayerReading> layers, PushHealthLayer layer) =>
      layers.firstWhere((PushLayerReading r) => r.layer == layer).state;

  String detailOf(List<PushLayerReading> layers, PushHealthLayer layer) =>
      layers.firstWhere((PushLayerReading r) => r.layer == layer).detail;

  group('الطبقات الخمسة بالترتيب', () {
    test('خمس طبقات، كل واحدة مرة واحدة، بالترتيب المعروض', () {
      final layers = evaluatePushLayers(const PushObservations());
      expect(
        layers.map((PushLayerReading r) => r.layer).toList(),
        <PushHealthLayer>[
          PushHealthLayer.token,
          PushHealthLayer.background,
          PushHealthLayer.banner,
          PushHealthLayer.open,
          PushHealthLayer.reply,
        ],
      );
      expect(
        layers.map((PushLayerReading r) => r.layer.label).toList(),
        <String>['التوكن', 'الخلفية', 'البانر', 'الفتح', 'الرد'],
      );
    });

    test('قراءة فاضية: مفيش طبقة بتقول تمام من غير دليل', () {
      final layers = evaluatePushLayers(const PushObservations());
      expect(stateOf(layers, PushHealthLayer.background), PushLayerState.notMeasured);
      expect(stateOf(layers, PushHealthLayer.open), PushLayerState.notMeasured);
      expect(stateOf(layers, PushHealthLayer.reply), PushLayerState.notMeasured);
      expect(detailOf(layers, PushHealthLayer.background), 'مفيش تنفيذ مسجل');
      expect(detailOf(layers, PushHealthLayer.open), 'مفيش دوسة مسجلة');
      expect(detailOf(layers, PushHealthLayer.reply), 'مفيش رد مسجل');
    });
  });

  group('١. التوكن', () {
    test('متسجل على السيرفر: تمام بالوقت', () {
      final layers = evaluatePushLayers(
        PushObservations(
          token: 'abc',
          tokenSavedAt: DateTime(2026, 12, 31, 9, 15),
        ),
      );
      expect(stateOf(layers, PushHealthLayer.token), PushLayerState.ok);
      expect(
        detailOf(layers, PushHealthLayer.token),
        contains('متسجل'),
      );
      expect(detailOf(layers, PushHealthLayer.token), contains('٩:١٥ ص'));
    });

    test('توكن موجود بس مش على السيرفر: مشكلة', () {
      final layers = evaluatePushLayers(const PushObservations(token: 'abc'));
      expect(stateOf(layers, PushHealthLayer.token), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.token), 'مش متسجل على السيرفر');
    });

    test('مفيش توكن خالص: مشكلة', () {
      final layers = evaluatePushLayers(const PushObservations());
      expect(stateOf(layers, PushHealthLayer.token), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.token), 'التوكن مش موجود');
    });

    test('مقدرناش نقرا التوكن: مش مقاس، مش «مش موجود»', () {
      // الفرق ده هو العيب: فشل قراءة كان بيتقري «مفيش توكن» فيطلع عيب
      // وهمي، أو العكس — «تمام» على توكن مش موجود.
      final layers = evaluatePushLayers(
        const PushObservations(tokenReadable: false),
      );
      expect(stateOf(layers, PushHealthLayer.token), PushLayerState.notMeasured);
    });
  });

  group('٢. الخلفية', () {
    test('معالج الخلفية اشتغل فعلًا: تمام بوقت آخر تنفيذ', () {
      final layers = evaluatePushLayers(
        PushObservations(backgroundRunAt: DateTime(2026, 12, 31, 6, 20)),
      );
      expect(stateOf(layers, PushHealthLayer.background), PushLayerState.ok);
      expect(detailOf(layers, PushHealthLayer.background), contains('٦:٢٠ ص'));
    });

    test('مفيش تنفيذ: مش مقاس (مش تمام ومش مشكلة)', () {
      final layers = evaluatePushLayers(const PushObservations());
      expect(stateOf(layers, PushHealthLayer.background), PushLayerState.notMeasured);
    });
  });

  group('٣. البانر', () {
    test('الإذن ممنوح: تمام', () {
      final layers = evaluatePushLayers(
        const PushObservations(permissionGranted: true),
      );
      expect(stateOf(layers, PushHealthLayer.banner), PushLayerState.ok);
      expect(detailOf(layers, PushHealthLayer.banner), 'الإذن ممنوح');
    });

    test('الإذن مقفول: مشكلة', () {
      final layers = evaluatePushLayers(
        const PushObservations(permissionGranted: false),
      );
      expect(stateOf(layers, PushHealthLayer.banner), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.banner), 'إشعارات النظام مقفولة');
    });

    test('الشانل مقفول لوحده: مشكلة حتى لو الإذن ممنوح', () {
      final layers = evaluatePushLayers(
        const PushObservations(permissionGranted: true, channelBlocked: true),
      );
      expect(stateOf(layers, PushHealthLayer.banner), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.banner), 'القناة مقفولة');
    });

    test('الحالة مش معروفة: مش مقاس', () {
      final layers = evaluatePushLayers(const PushObservations());
      expect(stateOf(layers, PushHealthLayer.banner), PushLayerState.notMeasured);
    });
  });

  group('٤. الفتح', () {
    test('آخر دوسة وصلت: تمام', () {
      final layers = evaluatePushLayers(
        const PushObservations(lastOpenReached: true),
      );
      expect(stateOf(layers, PushHealthLayer.open), PushLayerState.ok);
    });

    test('آخر دوسة ما وصلتش: مشكلة', () {
      final layers = evaluatePushLayers(
        const PushObservations(lastOpenReached: false),
      );
      expect(stateOf(layers, PushHealthLayer.open), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.open), 'آخر دوسة ما وصلتش');
    });
  });

  group('٥. الرد', () {
    test('آخر رد اتبعت: تمام', () {
      final layers = evaluatePushLayers(
        const PushObservations(lastReplyOk: true),
      );
      expect(stateOf(layers, PushHealthLayer.reply), PushLayerState.ok);
    });

    test('آخر رد فشل: مشكلة', () {
      final layers = evaluatePushLayers(
        const PushObservations(lastReplyOk: false),
      );
      expect(stateOf(layers, PushHealthLayer.reply), PushLayerState.problem);
      expect(detailOf(layers, PushHealthLayer.reply), 'آخر رد فشل');
    });
  });

  group('السجل اللي المسار الحقيقي بيكتبه', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('من غير أي حدث: كله null (يعني مش مقاس)', () async {
      final snapshot = await PushHealthLedger.instance.read();
      expect(snapshot.backgroundRunAt, isNull);
      expect(snapshot.lastOpenReached, isNull);
      expect(snapshot.lastReplyOk, isNull);
    });

    test('معالج الخلفية بيسجّل وقته، والشاشة بتقراه', () async {
      await PushHealthLedger.instance.recordBackgroundRun();
      final snapshot = await PushHealthLedger.instance.read();
      expect(snapshot.backgroundRunAt, isNotNull);
      final layers = evaluatePushLayers(
        PushObservations(backgroundRunAt: snapshot.backgroundRunAt),
      );
      expect(stateOf(layers, PushHealthLayer.background), PushLayerState.ok);
    });

    test('فتح فشل بعد فتح نجح: آخر نتيجة هي اللي بتتحسب', () async {
      await PushHealthLedger.instance.recordOpen(reached: true);
      await PushHealthLedger.instance.recordOpen(reached: false);
      final snapshot = await PushHealthLedger.instance.read();
      expect(snapshot.lastOpenReached, isFalse);
      expect(snapshot.lastOpenAt, isNotNull);
    });

    test('رد اتبعت بعد رد فشل: آخر نتيجة هي اللي بتتحسب', () async {
      await PushHealthLedger.instance.recordReply(ok: false);
      await PushHealthLedger.instance.recordReply(ok: true);
      final snapshot = await PushHealthLedger.instance.read();
      expect(snapshot.lastReplyOk, isTrue);
    });

    test('مسح السجل بيرجّع الطبقات لمش مقاس', () async {
      await PushHealthLedger.instance.recordReply(ok: true);
      await PushHealthLedger.instance.clear();
      final snapshot = await PushHealthLedger.instance.read();
      expect(snapshot.lastReplyOk, isNull);
    });
  });

  group('وقت قصير للعرض', () {
    test('النهارده: ساعة بس', () {
      expect(
        shortWhen(
          DateTime(2026, 12, 31, 9, 15),
          now: DateTime(2026, 12, 31, 20, 0),
        ),
        '٩:١٥ ص',
      );
    });

    test('امبارح: اليوم وبعده الساعة', () {
      final text = shortWhen(
        DateTime(2026, 12, 30, 18, 20),
        now: DateTime(2026, 12, 31, 9, 0),
      );
      expect(text, contains('أمس'));
      expect(text, contains('٦:٢٠ م'));
    });
  });
}
