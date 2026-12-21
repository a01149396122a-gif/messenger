import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'media_stalled.dart';

/// نتيجة PUT لملف على التخزين.
class PutResult {
  const PutResult(this.status, this.body);

  final int status;
  final String body;

  bool get ok => status >= 200 && status < 300;
}

/// رفع البايتس بـPUT على الويب مع نسبة تقدّم حقيقية.
///
/// `package:http` على الويب بتبعت الطلب كله مرة واحدة من غير أي حدث تقدّم،
/// فالمستخدم كان بيشوف سبينر لحد ما يخلص. XHR بيبعت `progress` على
/// `upload` كل ما جزء من البايتات يتمشّى، فالنسبة دي حقيقية مش تقدير.
///
/// كمان بنراقب السكوت: لو الرفع مش بيبلّغ أي تقدّم لمدة [stallTimeout]
/// بنلغي الطلب بـ`abort` ونرمي [MediaStalled]. من غير ده، رفع على شبكة
/// بتتنقل (واي فاي ← ٤G) كان بيفضل معلّق للأبد والشريط واقف عند نسبة.
Future<PutResult> putBytesWithProgress(
  Uri url,
  Map<String, String> headers,
  Uint8List bytes,
  void Function(double progress)? onProgress, {
  Duration stallTimeout = const Duration(seconds: 45), // design-lint: ok (مهلة شبكة، مش حركة)
}) {
  final xhr = web.XMLHttpRequest();
  final done = Completer<PutResult>();
  var stalled = false;
  Timer? watchdog;

  void armWatchdog() {
    watchdog?.cancel();
    watchdog = Timer(stallTimeout, () {
      if (done.isCompleted) return;
      stalled = true;
      // abort بيفتح حدث abort اللي بيكمّل الـCompleter بخطأ واضح.
      xhr.abort();
      if (!done.isCompleted) done.completeError(MediaStalled(stallTimeout.inSeconds));
    });
  }

  void finish(PutResult result) {
    watchdog?.cancel();
    if (done.isCompleted) return;
    done.complete(result);
  }

  void fail(Object error) {
    watchdog?.cancel();
    if (done.isCompleted) return;
    done.completeError(error);
  }

  xhr.open('PUT', url.toString());
  for (final header in headers.entries) {
    xhr.setRequestHeader(header.key, header.value);
  }
  xhr.responseType = 'text';

  // المؤقت بيتراجع مع كل تقدّم حقيقي، حتى لو مفيش مستمع للنسبة —
  // وإلا رفع شغال بس بطيء كان بيتلغى عند المهلة.
  xhr.upload.addEventListener(
    'progress',
    ((web.ProgressEvent event) {
      armWatchdog();
      final total = event.total;
      if (onProgress != null && event.lengthComputable && total > 0) {
        final value = event.loaded / total;
        onProgress(value.clamp(0.0, 1.0));
      }
    }).toJS,
  );

  xhr.addEventListener(
    'load',
    ((web.Event _) {
      onProgress?.call(1);
      finish(PutResult(xhr.status, xhr.responseText));
    }).toJS,
  );
  xhr.addEventListener(
    'error',
    ((web.Event _) {
      fail(StateError('upload failed: network error'));
    }).toJS,
  );
  xhr.addEventListener(
    'abort',
    ((web.Event _) {
      fail(stalled
          ? MediaStalled(stallTimeout.inSeconds)
          : StateError('upload failed: aborted'));
    }).toJS,
  );
  xhr.addEventListener(
    'timeout',
    ((web.Event _) {
      fail(StateError('upload failed: timeout'));
    }).toJS,
  );

  armWatchdog();
  xhr.send(bytes.toJS);
  return done.future;
}
