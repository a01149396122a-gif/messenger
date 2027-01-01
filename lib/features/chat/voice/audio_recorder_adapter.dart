/// التسجيل الصوتي من غير ما التطبيق يعرف مكتبة معيّنة.
///
/// كل حاجة في ماكينة الحالة بتتكلم مع [AudioRecorderAdapter] بس. لو المكتبة
/// اللي في `pubspec.yaml` اتغيّرت، أو جه إصدار ويب مختلف، التغيير بيحصل في
/// كلاس واحد بيوصّل الواجهة دي — مش في الشات ولا في الماكينة.
///
/// العقد اللي الماكينة بتعتمد عليه:
/// * [start] بتبدأ تسجيل في [filePath] وبترجع بعد ما التسجيل يبقى شغال فعلًا.
/// * [readDbFs] بترجع شدة الصوت الحالية بوحدة dBFS (من -160 لـ 0)، والقراءة
///   الفردية اللي تفشل مش بتوقف التسجيل.
/// * [stop] بترجع المسار النهائي (لو المكتبة غيّرت الامتداد مثلًا).
/// * [cancel] بتوقف وتمسح الملف المؤقت.
library;

import 'dart:async';

/// تسجيل صوتي جاهز للإرسال، بعد ما اتقفل وبقى له حجم وموجة.
class RecordedVoicePayload {
  const RecordedVoicePayload({
    required this.localId,
    required this.localPath,
    required this.durationMs,
    required this.byteSize,
    required this.waveformQuantized,
  });

  /// معرّف محلي بيتولد قبل الرفع، عشان الرسالة تظهر في الشات فورًا.
  final String localId;

  /// مسار الملف المؤقت على الجهاز (أو مكان التخزين المؤقت على الويب).
  final String localPath;

  /// مدة التسجيل بالمللي ثانية من عدّاد داخلي (مش ساعة الجهاز).
  final int durationMs;

  /// حجم الملف بالبايت.
  final int byteSize;

  /// الموجة المضغوطة: 48 رقم صحيح من 0 لـ 100.
  final List<int> waveformQuantized;
}

/// حالة الميكروفون كما أبلغت بها المنصة.
enum AudioCaptureState { recording, paused, stopped }

/// سبب انتهاء التسجيل الذي أبلغت به المنصة.
class AudioCaptureStop {
  const AudioCaptureStop({required this.reason, this.error});

  final String reason;
  final String? error;
}

/// الواجهة الوحيدة اللي الماكينة بتشوف بيها الميكروفون.
abstract interface class AudioRecorderAdapter {
  /// تغيّرات الحالة الصادرة من المنصة، بما فيها الانقطاع أو الفشل الخارجي.
  Stream<AudioCaptureState> get stateChanges;

  /// تفاصيل كل نهاية أبلغت بها المنصة.
  Stream<AudioCaptureStop> get stoppedEvents;

  /// هل الإذن ممنوح بالفعل (من غير ما نسأل المستخدم)؟
  Future<bool> hasPermission();

  /// سؤال الإذن — بيرجع true لو المستخدم وافق.
  Future<bool> requestPermission();

  /// بدء تسجيل في [filePath].
  Future<void> start({
    required String filePath,
    required int sampleRateHz,
    required int bitRateBps,
  });

  /// إيقاف مؤقت (التسجيل بيفضل مفتوح والملف بيتجمّع).
  Future<void> pause();

  /// استكمال بعد [pause].
  Future<void> resume();

  /// قفل التسجيل وترجيع المسار النهائي (null لو مفيش ملف).
  Future<String?> stop();

  /// إلغاء: إيقاف + مسح الملف المؤقت.
  Future<void> cancel();

  /// تحرير كل موارد المسجل وقنوات أحداثه.
  Future<void> dispose();

  /// شدة الصوت الحالية بوحدة dBFS.
  Future<double> readDbFs();
}

/// عمليات الملف المؤقت اللي الماكينة محتاجاها: الحجم والمسح.
///
/// الماكينة نفسها ما تعرفش `dart:io`: على الويب التسجيل في الذاكرة مفيش ملف
/// على القرص، وفي اختبارات الوحدة بنستخدم نسخة وهمية فمافيش I/O حقيقي في
/// وسط الزمن الوهمي. النسخة الحقيقية للموبايل هي `IoVoiceTempFileStore`.
abstract interface class VoiceTempFileStore {
  /// حجم الملف بالبايت (صفر لو مش موجود).
  Future<int> sizeOf(String path);

  /// مسح الملف لو موجود — الفشل مش بيكسر التسجيل.
  Future<void> delete(String path);
}
