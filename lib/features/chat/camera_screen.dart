import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../data/media_service.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'camera_capture.dart';
import 'media_preview_screen.dart' show previewForImage;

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

class _CameraScreenState extends State<CameraScreen> {
  PickedMedia? _media;
  List<ChatSummary>? _chats;
  bool _sending = false;
  bool _preparing = false;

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
    try {
      final prepared = await MediaService.instance.prepareImageForSend(original);
      return prepared.preferred;
    } catch (_) {
      return original;
    }
  }

  Future<void> _capture() async {
    final injected = widget.capture;
    // على الويب `image_picker` مالوش كاميرا (بيرجع null من غير أي واجهة)،
    // فزرار «افتح الكاميرا» هنا كان ميّت على الويب. [captureFromCamera]
    // بيفتح معاينة getUserMedia هناك (نفس الشات: خلفية + زرار تبديل)،
    // وعلى الموبايل بيمشي على كاميرا النظام زي الأول بالحرف.
    final picker = injected ?? () => captureFromCamera(context, video: false);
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
      await widget.repository.sendMessage(
        chatId: chat.id,
        senderId: widget.me.id,
        // نص الرسالة زي الشات: «صورة» للصور، واسم الملف لغيرها.
        text: isImage ? 'صورة' : media.name,
        type: isImage ? 'image' : 'file',
        metadata: media.toMetadata(path),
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
        child: previewForImage(
          bytes: media.bytes,
          path: media.localFile?.path,
        ),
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
                  const Icon(Icons.photo_camera_outlined,
                      size: Sizes.iconHero),
                  const SizedBox(height: Space.u16),
                  const Text('صوّر صورة وابعتها في أي محادثة'),
                  const SizedBox(height: Space.u16),
                  AppFilledButton.icon(
                    onPressed: _preparing ? null : _capture,
                    icon: _preparing
                        ? const SizedBox(
                            width: Space.u16,
                            height: Space.u16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.camera_alt),
                    label: Text(_preparing ? 'بجهّز الصورة' : 'افتح الكاميرا'),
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
