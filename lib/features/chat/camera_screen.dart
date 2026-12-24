import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../data/media_service.dart';
import '../../data/models/app_user.dart';
import '../../data/models/chat_summary.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';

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

  Future<void> _capture() async {
    final picker = widget.capture ??
        () => MediaService.instance.pickImage(camera: true);
    final media = await picker();
    if (!mounted || media == null) return;
    setState(() => _media = media);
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
      await widget.repository.sendMessage(
        chatId: chat.id,
        senderId: widget.me.id,
        text: media.name,
        type: 'file',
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
                  FilledButton.icon(
                    onPressed: _capture,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('افتح الكاميرا'),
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
                          const Icon(Icons.image_outlined),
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
