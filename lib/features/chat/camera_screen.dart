import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../data/media_service.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../design/widgets/camera_glyph.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import '../../data/video_media.dart';
import '../../data/video_service.dart';
import 'camera_capture.dart';
import 'media_preview_screen.dart' show VideoPreviewFrame, previewForImage;

/// شاشة الكاميرا: بتصوّر صورة/فيديو بكاميرا الجهاز، وبعدها تختار المحادثة
/// اللي هتتبعت لها. مفيش أيقونة كاميرا من غير الشاشة دي.
class CameraScreen extends StatefulWidget {
  const CameraScreen({
    super.key,
    required this.repository,
    required this.me,
    this.capture,
    this.upload,
  });

  final ChatRepository repository;
  final AppUser me;

  /// التقاط الصورة — بيتحقن في التست بدل كاميرا الجهاز.
  final Future<PickedMedia?> Function()? capture;

  /// الرفع — بيتحقن في التست بدل الشبكة.
  final Future<String> Function(ChatSummary chat, PickedMedia media)? upload;

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

/// وضع الكاميرا: صورة ولا فيديو.
///
/// قبل كده الشاشة دي كانت بتصوّر صورة بس (`video: false` ثابت)، والفيديو
/// كان متاح من الشات بس. و-٣ في المرجع: الكاميرا بتصوّر الاتنين.
enum _CaptureMode { photo, video }

class _CameraScreenState extends State<CameraScreen> {
  PickedMedia? _media;
  List<ChatSummary>? _chats;
  bool _sending = false;
  bool _preparing = false;
  _CaptureMode _mode = _CaptureMode.photo;

  @override
  void initState() {
    super.initState();
    unawaited(_loadChats());
  }

  Future<void> _loadChats() async {
    try {
      final chats = await widget.repository.loadChats();
      if (!mounted) return;
      setState(() => _chats = chats);
    } catch (_) {
      if (!mounted) return;
      setState(() => _chats = const <ChatSummary>[]);
    }
  }

  /// الضغط قبل الإرسال — نفس مسار الشات بالظبط.
  ///
  /// الشات بيمرّر كل صورة على [MediaService.prepareImageForSend] عشان
  /// الصورة تتبعت مضغوطة افتراضيًا، ومفتاح «الجودة الأصلية» في الإعدادات
  /// بيلغي الضغط. الشاشة دي كانت بتتخطى الخطوة دي خالص، فصور الكاميرا
  /// كانت بتوصل بحجمها الأصلي (٣-٥ ميجا للصورة) بينما نفس الصورة من
  /// المعرض بتوصل ٣٠٠ كيلو. ولو الضغط فشل بنكمّل بالأصل — الإرسال
  /// مايفشلش بسبب الضغط أبدًا.
  Future<PickedMedia> _prepare(PickedMedia original) async {
    if (!original.isImage || original.animated) return original;
    // فيديو: مفيش ضغط صور؛ المدة والمصغّرة بيتعملوا وقت الإرسال.
    try {
      final prepared = await MediaService.instance.prepareImageForSend(original);
      return prepared.preferred;
    } catch (_) {
      return original;
    }
  }

  /// رفع مصغّرة الفيديو. فشلها مش سبب يفشّل الإرسال: الفيديو بيتبعت
  /// ببديل بسيط على الفقاعة.
  Future<String?> _uploadThumb(ChatSummary chat, File thumb) async {
    try {
      final int size = await thumb.length();
      final int stamp = DateTime.now().millisecondsSinceEpoch;
      return await MediaService.instance.upload(
        chatId: chat.id,
        uid: widget.me.id,
        media: PickedMedia(
          file: thumb,
          name: 'مصغرة_$stamp.jpg',
          mime: 'image/jpeg',
          size: size,
          isImage: true,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _capture() async {
    if (_preparing) return;
    final injected = widget.capture;
    final bool video = _mode == _CaptureMode.video;
    // على الويب `image_picker` مالوش كاميرا (بيرجع null من غير أي واجهة)،
    // فزرار «افتح الكاميرا» هنا كان ميّت على الويب. [captureFromCamera]
    // بيفتح معاينة getUserMedia هناك (نفس الشات: خلفية + زرار تبديل)،
    // وعلى الموبايل بيمشي على كاميرا النظام زي الأول بالحرف.
    // الحقن في التست بيصوّر صورة؛ الوضع الحقيقي بيحدّد صورة ولا فيديو.
    final picker = injected ?? () => captureFromCamera(context, video: video);
    // الكاميرا ممكن ترفض لأسباب كتير (إذن مرفوض، الجهاز مشغول، مفيش كاميرا).
    // قبل كده الاستثناء كان بيطلع من غير أي رسالة، والمستخدم يحسب الزرار ميّت.
    final PickedMedia? picked;
    try {
      picked = await picker();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('مش قادر أفتح الكاميرا')),
      );
      return;
    }
    if (!mounted || picked == null) return;
    setState(() => _preparing = true);
    final media = await _prepare(picked);
    if (!mounted) return;
    setState(() {
      _preparing = false;
      _media = media;
    });
  }

  Future<void> _sendTo(ChatSummary chat) async {
    final media = _media;
    if (media == null || _sending) return;
    setState(() => _sending = true);
    try {
      final path = await (widget.upload?.call(chat, media) ??
          MediaService.instance.upload(
            chatId: chat.id,
            uid: widget.me.id,
            media: media,
          ));
      // النوع لازم يعكس إن دي صورة: قبل كده كان 'file' ثابت، فالصورة
      // كانت بتوصل كملف مش صورة — من غير فقاعة صورة، ومن غير معاينة
      // ولا ضغط ولا مصغّرة في المعرض. نفس القاعدة المستخدمة في
      // chat_screen: media.isImage ? 'image' : 'file'.
      final bool isImage = media.isImage;
      // فيديو: مصغّرة ومدة، زي مسار الإرسال في الشات بالحرف. من غيرهم
      // الفيديو بيوصل بلا صورة ولا طول على الفقاعة، والمستخدم يحسب إن
      // التصوير مش شغال.
      String? thumbPath;
      int durationMs = 0;
      final File? videoFile = media.isVideo ? media.localFile : null;
      if (videoFile != null) {
        final File? thumb = await VideoService.instance.thumbnailFor(videoFile);
        final Duration? duration =
            await VideoService.instance.durationOf(videoFile);
        durationMs = duration?.inMilliseconds ?? 0;
        if (thumb != null) {
          thumbPath = await _uploadThumb(chat, thumb);
          await VideoService.instance.discard(thumb);
        }
      }
      if (!mounted) return;
      await widget.repository.sendMessage(
        chatId: chat.id,
        senderId: widget.me.id,
        // نص الرسالة زي الشات: «صورة» للصور، واسم الفيديو من غير امتداد،
        // واسم الملف لغيرهم.
        text: isImage
            ? 'صورة'
            : media.isVideo
                ? VideoMedia.displayName(media.name)
                : media.name,
        type: isImage ? 'image' : 'file',
        metadata: <String, dynamic>{
          ...media.toMetadata(path),
          if (thumbPath != null) 'thumb': thumbPath,
          if (durationMs > 0) 'duration_ms': durationMs,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('اتبعتت')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text('مش قادر أبعت: $error')));
    }
  }

  /// مصغّرة الصورة اللي لسه متصوّرة.
  ///
  /// قبل كده كان أيقونة صورة رمادية + اسم الملف، فالمستخدم مش شايف اللي
  /// صوّره قبل ما يبعته. بنستخدم نفس مسار المعاينة بتاع الشات
  /// ([previewForImage]) عشان الذاكرة على الويب والملف على الموبايل.
  Widget _thumb(PickedMedia media) {
    return ClipRRect(
      borderRadius: const BorderRadius.all(Radius.circular(Radii.r8)),
      child: SizedBox(
        width: Space.u48,
        height: Space.u48,
        child: media.isVideo
            // فيديو: أول فريم حقيقي بدل مربع رمادي — المستخدم يشوف اللي
            // صوّره قبل ما يبعته.
            ? VideoPreviewFrame(
                path: media.localFile?.path,
                bytes: media.bytes,
                mime: media.mime,
              )
            : previewForImage(
                bytes: media.bytes,
                path: media.localFile?.path,
              ),
      ),
    );
  }

  /// كبسولة «صورة / فيديو»: اختيار وضع الكاميرا قبل ما تفتح.
  Widget _modePill() {
    Widget segment(_CaptureMode mode, IconData icon, String label) {
      final bool selected = _mode == mode;
      return Expanded(
        child: InkWell(
          key: ValueKey<String>('camera-mode-${mode.name}'),
          borderRadius: BorderRadius.circular(Radii.pill),
          onTap: _preparing || _sending
              ? null
              : () => setState(() => _mode = mode),
          child: Container(
            height: Space.u40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? context.colors.accentGoldSubtle : null,
              borderRadius: BorderRadius.circular(Radii.pill),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  icon,
                  size: Sizes.iconSm,
                  color: selected
                      ? context.colors.accentGold
                      : context.colors.textSecondary,
                ),
                const SizedBox(width: Space.u6),
                Text(
                  label,
                  style: context.typography.meta.copyWith(
                    color: selected
                        ? context.colors.textPrimary
                        : context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      width: CameraMetrics.modePillWidth,
      padding: const EdgeInsets.all(Space.u4),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(
          color: context.colors.border,
          width: context.sizes.borderWidth,
        ),
      ),
      child: Row(
        children: <Widget>[
          segment(_CaptureMode.photo, Icons.photo_camera_outlined, 'صورة'),
          segment(_CaptureMode.video, Icons.videocam_outlined, 'فيديو'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = _media;
    final chats = _chats;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(media == null ? 'كاميرا' : 'ابعت لمين؟'),
      body: media == null
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  CameraGlyph(size: Sizes.iconHero, color: context.colors.accentGold),
                  const SizedBox(height: Space.u16),
                  Text(
                    _mode == _CaptureMode.video
                        ? 'صوّر فيديو وابعته في أي محادثة'
                        : 'صوّر صورة وابعتها في أي محادثة',
                  ),
                  const SizedBox(height: Space.u16),
                  _modePill(),
                  const SizedBox(height: Space.u16),
                  AppFilledButton.icon(
                    onPressed: _preparing ? null : _capture,
                    icon: _preparing
                        ? const SizedBox(
                            width: Space.u16,
                            height: Space.u16,
                            child: CircularProgressIndicator(strokeWidth: Sizes.spinnerStroke),
                          )
                        : Icon(
                            _mode == _CaptureMode.video
                                ? Icons.videocam
                                : Icons.camera_alt,
                          ),
                    label: Text(
                      _preparing
                          ? 'بجهّز'
                          : _mode == _CaptureMode.video
                              ? 'صوّر فيديو'
                              : 'افتح الكاميرا',
                    ),
                  ),
                ],
              ),
            )
          : chats == null
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: <Widget>[
                          _thumb(media),
                          const SizedBox(width: Space.u12),
                          Expanded(
                            child: Text(
                              media.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          TextButton(
                            onPressed: _sending
                                ? null
                                : () => setState(() => _media = null),
                            child: const Text('صوّر تاني'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                          Space.u16, Space.u12, Space.u16, Space.u6),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text('ابعت لمين؟',
                            style: context.texts.labelMedium?.copyWith(
                                color: context.colors.textSecondary)),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: chats.length,
                        itemBuilder: (BuildContext context, int index) {
                          final chat = chats[index];
                          return ListTile(
                            title: Text(chat.titleFor(widget.me.id)),
                            subtitle: Text(chat.lastMessageText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis),
                            onTap: _sending ? null : () => _sendTo(chat),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
