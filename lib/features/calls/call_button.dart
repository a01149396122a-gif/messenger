import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../permissions/permission_prompt.dart';
import 'call_service.dart';

/// زرار المكالمة الصوتية اللي بيتحط في هيدر المحادثة.
///
/// كل اللي محتاجه: المحادثة والطرف التاني. مش فيه أي منطق WebRTC هنا —
/// بيسلّم لـ[CallService] وبس.
class CallButton extends StatelessWidget {
  const CallButton({
    super.key,
    required this.chatId,
    required this.peerId,
    required this.peerName,
    this.peerAvatar,
    this.isGroup = false,
  });

  final String chatId;
  final String peerId;
  final String peerName;

  /// مسار صورة الطرف التاني (اختياري) — بتظهر في شاشة المكالمة.
  final String? peerAvatar;
  final bool isGroup;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.call),
      tooltip: 'مكالمة صوتية',
      onPressed: () => VoiceCall.launch(
        context,
        chatId: chatId,
        peerId: peerId,
        peerName: peerName,
        peerAvatar: peerAvatar,
        isGroup: isGroup,
      ),
    );
  }
}

/// نقطة الدخول الوحيدة للمكالمة من الواجهة.
class VoiceCall {
  const VoiceCall._();

  /// بتبدأ مكالمة صوتية مع [peerId] في المحادثة [chatId].
  ///
  /// في محادثة جماعية مفيش مكالمة: بتظهر رسالة قصيرة والسلام.
  static Future<void> launch(
    BuildContext context, {
    required String chatId,
    required String peerId,
    required String peerName,
    String? peerAvatar,
    bool isGroup = false,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (isGroup || peerId.isEmpty) {
      messenger?.showSnackBar(const SnackBar(
        content: Text('المكالمات الصوتية للمحادثات الفردية بس'),
      ));
      return;
    }
    // إذن الميكروفون على المنصات اللي مفيهاش قناة الأذونات (الويب) بيرمي
    // MissingPluginException — قبل كده كان بيوقف بدء المكالمة في صمت.
    // على الويب المتصفح نفسه هو اللي بيطلب الإذن وقت getUserMedia.
    PermissionOutcome? outcome;
    try {
      outcome = await askForPermission(context, AppPermission.microphone);
    } catch (_) {
      outcome = null;
    }
    if (outcome == PermissionOutcome.denied ||
        outcome == PermissionOutcome.blocked) {
      messenger?.showSnackBar(const SnackBar(
        content: Text('المكالمة محتاجة إذن الميكروفون'),
      ));
      return;
    }
    await CallService.instance.startCall(
      chatId: chatId,
      calleeId: peerId,
      peerName: peerName,
      peerAvatar: peerAvatar,
    );
  }
}
