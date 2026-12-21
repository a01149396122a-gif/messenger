import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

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
Future<PutResult> putBytesWithProgress(
  Uri url,
  Map<String, String> headers,
  Uint8List bytes,
  void Function(double progress)? onProgress,
) {
  final xhr = web.XMLHttpRequest();
  final done = Completer<PutResult>();

  xhr.open('PUT', url.toString());
  for (final header in headers.entries) {
    xhr.setRequestHeader(header.key, header.value);
  }
  xhr.responseType = 'text';

  if (onProgress != null) {
    xhr.upload.addEventListener(
      'progress',
      ((web.ProgressEvent event) {
        final total = event.total;
        if (event.lengthComputable && total > 0) {
          final value = event.loaded / total;
          onProgress(value.clamp(0.0, 1.0));
        }
      }).toJS,
    );
  }

  xhr.addEventListener(
    'load',
    ((web.Event _) {
      if (done.isCompleted) return;
      onProgress?.call(1);
      done.complete(PutResult(xhr.status, xhr.responseText));
    }).toJS,
  );
  xhr.addEventListener(
    'error',
    ((web.Event _) {
      if (done.isCompleted) return;
      done.completeError(StateError('upload failed: network error'));
    }).toJS,
  );
  xhr.addEventListener(
    'abort',
    ((web.Event _) {
      if (done.isCompleted) return;
      done.completeError(StateError('upload failed: aborted'));
    }).toJS,
  );
  xhr.addEventListener(
    'timeout',
    ((web.Event _) {
      if (done.isCompleted) return;
      done.completeError(StateError('upload failed: timeout'));
    }).toJS,
  );

  xhr.send(bytes.toJS);
  return done.future;
}
