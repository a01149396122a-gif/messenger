import 'package:flutter/foundation.dart';

import '../../../core/attachments/attachment_limits.dart';

/// حالات مسار المرفق الثمانية (المواصفة).
enum AttachmentState {
  idle,
  picked,
  oversize,
  unsupported,
  uploading,
  pausedOffline,
  failed,
  done,
}

/// نتيجة فحص ملف قبل الرفع.
enum AttachmentCheck { ok, unsupported, oversize }

/// حالة المرفق الواحد من الاختيار للرفع — آلة حالات صريحة عشان الانتقالات
/// تبقى مفهومة ومختبرة بدل شروط متفرقة في الشاشة.
///
/// ترتيب الفحص: النوع الأول بعدين الحجم — عشان مستخدم اختار ملف .exe بحجم
/// 80 ميجا ما يتقالوش «اختار ملف أصغر» فيضغطه ويترفض تاني.
class AttachmentController extends ChangeNotifier {
  AttachmentState _state = AttachmentState.idle;
  AttachmentState get state => _state;

  String? _name;
  String? get name => _name;

  int _totalBytes = 0;
  int get totalBytes => _totalBytes;

  int _uploadedBytes = 0;
  int get uploadedBytes => _uploadedBytes;

  String? _rejectedExtension;
  String? get rejectedExtension => _rejectedExtension;

  int _attempts = 0;
  int get attempts => _attempts;

  /// هل الملف فوق حد التحذير (10 ميجا)؟
  bool get isLarge => _totalBytes >= AttachmentLimits.largeFileWarningBytes;

  /// نسبة الرفع 0..1.
  double get progress => _totalBytes <= 0
      ? 0
      : (_uploadedBytes / _totalBytes).clamp(0.0, 1.0).toDouble();

  /// فحص ملف: النوع الأول، وبعده الحجم.
  static AttachmentCheck check({required String name, required int bytes}) {
    if (!AttachmentLimits.isAllowedExtension(name)) {
      return AttachmentCheck.unsupported;
    }
    if (bytes > AttachmentLimits.maxBytes) return AttachmentCheck.oversize;
    return AttachmentCheck.ok;
  }

  /// اختيار ملف جديد. بيرجع الحالة اللي وصلها عشان الشاشة تعرض الديالوج
  /// المناسب أو تكمّل للمعاينة.
  AttachmentState pick({required String name, required int bytes}) {
    _name = name;
    _totalBytes = bytes;
    _uploadedBytes = 0;
    _attempts = 0;
    _rejectedExtension = null;
    final result = check(name: name, bytes: bytes);
    switch (result) {
      case AttachmentCheck.unsupported:
        final dot = name.lastIndexOf('.');
        _rejectedExtension = dot < 0 ? name : name.substring(dot + 1);
        _state = AttachmentState.unsupported;
      case AttachmentCheck.oversize:
        _state = AttachmentState.oversize;
      case AttachmentCheck.ok:
        _state = AttachmentState.picked;
    }
    notifyListeners();
    return _state;
  }

  void startUpload() {
    if (_state != AttachmentState.picked &&
        _state != AttachmentState.pausedOffline &&
        _state != AttachmentState.failed) {
      return;
    }
    _state = AttachmentState.uploading;
    notifyListeners();
  }

  void onProgress(int uploadedBytes) {
    if (_state != AttachmentState.uploading) return;
    _uploadedBytes = uploadedBytes.clamp(0, _totalBytes).toInt();
    notifyListeners();
  }

  void onOffline() {
    if (_state != AttachmentState.uploading) return;
    _state = AttachmentState.pausedOffline;
    notifyListeners();
  }

  /// محاولة تلقائية واحدة (3s / 8s / 20s).
  void onAttemptFailed() {
    if (_state != AttachmentState.uploading &&
        _state != AttachmentState.pausedOffline) {
      return;
    }
    _attempts++;
    _state = _attempts >= 3
        ? AttachmentState.failed
        : AttachmentState.pausedOffline;
    notifyListeners();
  }

  void onDone() {
    if (_state != AttachmentState.uploading) return;
    _state = AttachmentState.done;
    notifyListeners();
  }

  void fail() {
    if (_state == AttachmentState.idle || _state == AttachmentState.done) return;
    _state = AttachmentState.failed;
    notifyListeners();
  }

  /// إلغاء/إغلاق/حذف: رجوع للحالة الابتدائية.
  void reset() {
    _state = AttachmentState.idle;
    _name = null;
    _totalBytes = 0;
    _uploadedBytes = 0;
    _attempts = 0;
    _rejectedExtension = null;
    notifyListeners();
  }
}
