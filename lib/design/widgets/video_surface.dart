// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui
// مش جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// سطح عرض الفيديو — بيعوّض فرق الويب عن الموبايل.
///
/// على الموبايل الفيديو بيتزرع في الكانفس نفسه، فأي حاجة عادية (AspectRatio،
/// ClipRRect، Stack) شغالة زي ما هي.
///
/// على الويب الفيديو **عنصر HTML منفصل** فوق الكانفس، وفلاتر بتحسب مكانه
/// ومقاسه وتحطهم CSS. أي طبقة قص (ClipRRect) أو تحويل حواليه بتخلي العنصر
/// يطلع في مكان غلط — شفناه بيطلع بره الفقاعة بانعكاس أفقي في RTL وبمقاس
/// ٢٢٠×١٦ بدل ٢٢٠×١٢٤. عشان كده على الويب:
/// - مقاس صريح (SizedBox) من غير AspectRatio ولا Stack،
/// - وDirectionality LTR حواليه: حساب مكان العنصر بياخد اتجاه النص من
///   الشجرة، وفي RTL بيتعكس أفقيًا.
///
/// اللي بيستخدم الويدجت لازم يبعد عنه أي ClipRRect على الويب (القص مش
/// بيتطبق على العنصر أصلًا، وفايدته الوحيدة إنه بيكسر المكان).
class VideoSurface extends StatelessWidget {
  const VideoSurface({
    super.key,
    required this.controller,
    required this.width,
    required this.height,
  });

  final VideoPlayerController controller;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final surface = SizedBox(
      width: width,
      height: height,
      child: VideoPlayer(controller),
    );
    if (!kIsWeb) return surface;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: surface,
    );
  }
}
