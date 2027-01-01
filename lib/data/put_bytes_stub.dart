import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// نتيجة PUT لملف على التخزين.
class PutResult {
  const PutResult(this.status, this.body);

  final int status;
  final String body;

  bool get ok => status >= 200 && status < 300;
}

/// رفع البايتس بـPUT مع نسبة تقدّم.
///
/// النسخة دي (غير الويب) بتستخدم `package:http` — مفيش تقدّم بايت ببايت
/// فيها، فبنبلّغ 100% لما تخلص. الويب عنده XHR وبيقدر يبلّغ بنسبة حقيقية.
///
/// المهلة هنا سقف إجمالي (مش سكوت) لأن مفيش أحداث تقدّم نقدر نبني عليها:
/// ١٠ دقايق كفاية لأكبر ملف على أبطأ خط متوقع، وأي حاجة أطول من كده
/// معناها إن الطلب معلّق.
Future<PutResult> putBytesWithProgress(
  Uri url,
  Map<String, String> headers,
  Uint8List bytes,
  void Function(double progress)? onProgress, {
  Duration stallTimeout = const Duration(minutes: 10), // design-lint: ok (مهلة شبكة، مش حركة)
}) async {
  final response =
      await http.put(url, headers: headers, body: bytes).timeout(stallTimeout);
  onProgress?.call(1);
  return PutResult(response.statusCode, response.body);
}
