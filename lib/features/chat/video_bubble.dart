import 'package:flutter/material.dart';

import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import 'cached_media_image.dart';
import 'video_player_screen.dart';

/// مشغل الفيديو النشط — واحد بس في الوقت نفسه.
///
/// الشاشة الكاملة هي اللي بتفتحه وتقفله، فالضمان هنا بسيط: لو اتحاول فتح
/// تاني، الأول بيتقفل (الشاشة نفسها بتتمسح).
class VideoPlayback {
  VideoPlayback._();

  static final VideoPlayback instance = VideoPlayback._();

  /// الـ id بتاع الرسالة اللي بتتشغل دلوقتي، أو null.
  final ValueNotifier<String?> active = ValueNotifier<String?>(null);

  void play(String messageId) {
    if (active.value != messageId) active.value = messageId;
  }

  void stop(String messageId) {
    if (active.value == messageId) active.value = null;
  }

  void stopAll() {
    active.value = null;
  }
}

/// فقاعة فيديو: صورة مصغرة + شارة تشغيل، والضغط في أي مكان فيها بيفتح
/// المشغّل كامل الشاشة.
///
/// المشغّل نفسه مش جوّه الفقاعة عن قصد: عنصر الفيديو على الويب بيتحط في
/// الـDOM بإحداثيات مطلقة، وأي حاجة حواليه (قص، اسكرول، RTL) بتعرّضه
/// للانزلاق بره مكانه. شاشة كاملة = حاوية واحدة ثابتة وأزرار واضحة.
class VideoBubble extends StatelessWidget {
  const VideoBubble({super.key, required this.message, this.maxWidth = 220});

  final ChatMessage message;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (message.mediaExpired) {
      return Container(
        width: maxWidth,
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.md,
          vertical: context.spacing.md,
        ),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(context.radii.lg),
          border: Border.all(color: context.colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.videocam_off_outlined, size: 18, color: context.colors.textSecondary),
            SizedBox(width: context.spacing.sm),
            Flexible(
              child: Text(
                'الفيديو ده اتشال لتوفير المساحة',
                style: context.typography.meta.copyWith(color: context.colors.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    final height = maxWidth * 9 / 16;
    final thumb = message.thumbnailPath;
    final seconds = message.videoSeconds;

    return Semantics(
      button: true,
      label: 'فيديو${seconds > 0 ? '، الطول $seconds ثانية' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => showVideoPlayer(context, message),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: maxWidth,
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (thumb != null && thumb.isNotEmpty)
                  CachedMediaImage(
                    path: thumb,
                    fit: BoxFit.cover,
                    placeholder: Container(color: context.colors.mediaScrimSoft),
                    errorWidget: Container(color: context.colors.mediaScrim),
                  )
                else
                  Container(
                    color: context.colors.mediaScrim,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.movie_outlined,
                      color: context.colors.onMediaDim,
                      size: 28,
                    ),
                  ),
                Center(
                  child: Container(
                    height: 44,
                    width: 44,
                    decoration: BoxDecoration(
                      color: context.colors.mediaScrimStrong,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      color: context.colors.onMedia,
                      size: 28,
                    ),
                  ),
                ),
                if (seconds > 0)
                  PositionedDirectional(
                    bottom: 6,
                    end: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: context.colors.mediaScrimStrong,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        _clock(Duration(seconds: seconds)),
                        style: TextStyle(
                          fontSize: 11, // design-lint: ok
                          color: context.colors.onMedia,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _clock(Duration value) {
    final total = value.inSeconds;
    final minutes = (total ~/ 60).toString();
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }
}
