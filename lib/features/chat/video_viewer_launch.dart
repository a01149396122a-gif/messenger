import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/media_service.dart';
import '../../domain/models/message.dart';
import 'media_viewer.dart';
import 'video_bubble.dart' show VideoPlayback;

/// فتح الفيديو في **نفس** مشغّل العارض الكامل ([ViewerVideoPane]).
///
/// قبل كده فقاعة الشات كانت بتفتح `video_player_screen.dart`، والمعرض
/// بيفتح نفس الفيديو في العارض اللي فيه تحكّم كامل (إخفاء، سرعة، ±١٠).
/// يعني نفس الملف بواجهتين: اللي جاي من الشات كان بياخد النسخة الفقيرة.
/// كل مداخل الفيديو بقت تعدّي من هنا.
Future<void> openVideoViewer(
  BuildContext context,
  ChatMessage message, {
  Duration? position,
}) async {
  final String? path = message.attachmentPath;
  if (path == null || path.isEmpty) return;
  final String id = message.id;
  final ValueNotifier<String?> expanded = VideoPlayback.instance.expanded;
  // الفقاعة بتسكت وتهدى طول ما المشغّل مفتوح، وبتكمّل لما يتقفل — من غير
  // ده كان الفيديو بيشتغل مرتين: مرة في الفقاعة ومرة في العارض.
  expanded.value = id;
  try {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MediaViewer(
          items: <MediaViewerItem>[
            MediaViewerItem(
              path: path,
              thumbPath: message.thumbnailPath,
              width: (message.metadata?['width'] as num?)?.toDouble(),
              height: (message.metadata?['height'] as num?)?.toDouble(),
              // مرجع الرسالة: منه العارض يعرف إنه فيديو، ومنه أفعال
              // الرسالة لما الشات يمرّرها.
              message: message,
            ),
          ],
          // على الويب الفيديو بيتشغّل من غير resolver (المشغّل بيجيب اللينك
          // بنفسه)، لكن التحميل والمصغّرة بيعتمدوا عليه — نفس اللي
          // chat_screen بيعمله بالحرف.
          resolveUrl: kIsWeb ? MediaService.instance.signedUrl : null,
          // نفس الثانية اللي وقف عندها في الفقاعة، مش من الأول.
          initialVideoPosition: position,
        ),
      ),
    );
  } finally {
    if (expanded.value == id) expanded.value = null;
  }
}
