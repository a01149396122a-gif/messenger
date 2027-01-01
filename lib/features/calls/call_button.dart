import 'package:flutter/material.dart';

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
    // مفيش بوابة إذن هنا: الرنين بيتبعت للطرف التاني الأول حتى لو مايك
    // المتصل فيه مشكلة. المايك بيتطلب جوه startCall بعد ما الجلسة تتسجل،
    // ولو فشل بيبان السبب في شاشة المكالمة مع إعادة محاولة أو إلغاء.
    //
    // من غير تسجيل دخول مفيش مين يتصل: startCall بترجع صامتة، فالزرار كان
    // بيبان ميت. بنقول السبب في سطر واحد بدل السكوت.
    if (!CallService.instance.isSignedIn) {
      messenger?.showSnackBar(const SnackBar(
        content: Text('لازم تسجل دخول الأول عشان تعمل مكالمة'),
      ));
      return;
    }
    await CallService.instance.startCall(
      chatId: chatId,
      calleeId: peerId,
      peerName: peerName,
      peerAvatar: peerAvatar,
    );
    // مكالمة السيرفر رفضها ما بتفتحش شاشة (`callId` بيفضل null)، ورسالة
    // `CallService.notices` بتوصل عن طريق `call_navigator` — واللي ممكن
    // يكون مش نشط في اللحظة دي، فالرسالة كانت بتضيع والمستخدم يشوف زرار
    // ميّت. بنعرضها هنا من مكان الضغط نفسه.
    final CallUiState after = CallService.instance.state;
    final bool opened = after.callId != null ||
        after.phase == CallPhase.outgoing ||
        after.phase == CallPhase.connecting ||
        after.phase == CallPhase.active ||
        after.phase == CallPhase.incoming;
    if (!opened) {
      final String text = (after.note ?? '').isNotEmpty
          ? after.note!
          : CallService.callUnavailableText;
      messenger?.showSnackBar(SnackBar(content: Text(text)));
    }
  }
}
