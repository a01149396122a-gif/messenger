import '../design/numerals.dart';

/// مسار الإشعار الخمس طبقات: كل طبقة بتتقاس لوحدها.
///
/// ليه؟ «الإشعار مش بيوصل» مش سبب واحد. المسار كامل:
///   السيرفر بيبعت → التوكن متسجل؟ → FCM بينادي معالج الخلفية (التطبيق
///   مقفول)؟ → النظام بيسمح بالبانر؟ → الدوسة بتوصل للمحادثة الصح؟ →
///   إجراء الإشعار (الرد السريع) بينفّذ؟
/// لو أي طبقة واقعة، الباقي بيبان سليم وهو مش شغال. الشاشة بتعرض الطبقات
/// الخمسة بحالتها الحقيقية، واللي مش مقاس بتقول عليه «مش مقاس» بدل ما تدّي
/// «تمام» كدابة.
enum PushHealthLayer { token, background, banner, open, reply }

extension PushHealthLayerLabel on PushHealthLayer {
  /// اسم قصير يبان في سطر واحد.
  String get label {
    switch (this) {
      case PushHealthLayer.token:
        return 'التوكن';
      case PushHealthLayer.background:
        return 'الخلفية';
      case PushHealthLayer.banner:
        return 'البانر';
      case PushHealthLayer.open:
        return 'الفتح';
      case PushHealthLayer.reply:
        return 'الرد';
    }
  }
}

/// حالة الطبقة. [notMeasured] مش «سليم» ومش «فشل»: مفيش حدث حصل نقيس عليه.
enum PushLayerState { ok, problem, notMeasured }

extension PushLayerStateLabel on PushLayerState {
  String get label {
    switch (this) {
      case PushLayerState.ok:
        return 'تمام';
      case PushLayerState.problem:
        return 'مشكلة';
      case PushLayerState.notMeasured:
        return 'مش مقاس';
    }
  }
}

class PushLayerReading {
  const PushLayerReading(this.layer, this.state, this.detail);

  final PushHealthLayer layer;
  final PushLayerState state;

  /// سطر واحد قصير: «متسجل — آخر تحديث ٩:١٥ ص».
  final String detail;
}

/// الخام اللي الشاشة بتقراه من الجهاز.
///
/// كل حقل `null` معناه «مش مقاس» — وده مقصود: الغياب مش دليل نجاح ولا
/// دليل فشل. [tokenReadable] بس هو اللي بيفرّق بين «مفيش توكن» (عيب) و«مش
/// قادرين نقرا» (مش مقاس): الاتنين بيرجّعوا توكن فاضي.
class PushObservations {
  const PushObservations({
    this.tokenReadable = true,
    this.token,
    this.tokenSavedAt,
    this.backgroundRunAt,
    this.permissionGranted,
    this.channelBlocked,
    this.lastOpenReached,
    this.lastReplyOk,
  });

  final bool tokenReadable;
  final String? token;

  /// وقت آخر تحديث للصف في `device_tokens` — null معناها إن التوكن مش
  /// متسجل على السيرفر (أو السؤال نفسه فشل).
  final DateTime? tokenSavedAt;
  final DateTime? backgroundRunAt;
  final bool? permissionGranted;

  /// شانل الرسايل نفسه مقفول من إعدادات النظام؟ null = مش مقاس.
  final bool? channelBlocked;
  final bool? lastOpenReached;
  final bool? lastReplyOk;
}

/// الطبقات الخمسة بحالتها، بالترتيب اللي المستخدم بيفكر بيه.
List<PushLayerReading> evaluatePushLayers(PushObservations o) {
  return <PushLayerReading>[
    _tokenLayer(o),
    _backgroundLayer(o),
    _bannerLayer(o),
    _openLayer(o),
    _replyLayer(o),
  ];
}

PushLayerReading _tokenLayer(PushObservations o) {
  if (!o.tokenReadable) {
    return const PushLayerReading(
      PushHealthLayer.token,
      PushLayerState.notMeasured,
      'مش مقاس',
    );
  }
  final token = o.token ?? '';
  if (token.isEmpty) {
    return const PushLayerReading(
      PushHealthLayer.token,
      PushLayerState.problem,
      'التوكن مش موجود',
    );
  }
  final savedAt = o.tokenSavedAt;
  if (savedAt == null) {
    return const PushLayerReading(
      PushHealthLayer.token,
      PushLayerState.problem,
      'مش متسجل على السيرفر',
    );
  }
  return PushLayerReading(
    PushHealthLayer.token,
    PushLayerState.ok,
    'متسجل — آخر تحديث ${shortWhen(savedAt)}',
  );
}

PushLayerReading _backgroundLayer(PushObservations o) {
  final at = o.backgroundRunAt;
  if (at == null) {
    return const PushLayerReading(
      PushHealthLayer.background,
      PushLayerState.notMeasured,
      'مفيش تنفيذ مسجل',
    );
  }
  return PushLayerReading(
    PushHealthLayer.background,
    PushLayerState.ok,
    'آخر تنفيذ: ${shortWhen(at)}',
  );
}

PushLayerReading _bannerLayer(PushObservations o) {
  final granted = o.permissionGranted;
  if (granted == null) {
    return const PushLayerReading(
      PushHealthLayer.banner,
      PushLayerState.notMeasured,
      'مش مقاس',
    );
  }
  if (!granted) {
    return const PushLayerReading(
      PushHealthLayer.banner,
      PushLayerState.problem,
      'إشعارات النظام مقفولة',
    );
  }
  if (o.channelBlocked == true) {
    return const PushLayerReading(
      PushHealthLayer.banner,
      PushLayerState.problem,
      'القناة مقفولة',
    );
  }
  return const PushLayerReading(
    PushHealthLayer.banner,
    PushLayerState.ok,
    'الإذن ممنوح',
  );
}

PushLayerReading _openLayer(PushObservations o) {
  final reached = o.lastOpenReached;
  if (reached == null) {
    return const PushLayerReading(
      PushHealthLayer.open,
      PushLayerState.notMeasured,
      'مفيش دوسة مسجلة',
    );
  }
  if (!reached) {
    return const PushLayerReading(
      PushHealthLayer.open,
      PushLayerState.problem,
      'آخر دوسة ما وصلتش',
    );
  }
  return const PushLayerReading(
    PushHealthLayer.open,
    PushLayerState.ok,
    'آخر دوسة فتحت المحادثة',
  );
}

PushLayerReading _replyLayer(PushObservations o) {
  final ok = o.lastReplyOk;
  if (ok == null) {
    return const PushLayerReading(
      PushHealthLayer.reply,
      PushLayerState.notMeasured,
      'مفيش رد مسجل',
    );
  }
  if (!ok) {
    return const PushLayerReading(
      PushHealthLayer.reply,
      PushLayerState.problem,
      'آخر رد فشل',
    );
  }
  return const PushLayerReading(
    PushHealthLayer.reply,
    PushLayerState.ok,
    'آخر رد اتبعت',
  );
}

/// وقت قصير للعرض: «٩:١٥ ص» النهارده، و«أمس ٦:٢٠ م» لغيره.
///
/// الأرقام من [Ar] زي باقي التطبيق، واليوم من [Ar.dayLabel] عشان «أمس»
/// تبقى كلمة مش تاريخ.
String shortWhen(DateTime at, {DateTime? now}) {
  final DateTime current = now ?? DateTime.now();
  final DateTime local = at.toLocal();
  final DateTime today = DateTime(current.year, current.month, current.day);
  final DateTime day = DateTime(local.year, local.month, local.day);
  final String clock = Ar.clock12(local);
  if (day == today) return clock;
  return '${Ar.dayLabel(local, now: current)} $clock';
}
