import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../data/message_delivery.dart';
import '../../domain/models/app_user.dart';
import '../../domain/models/chat_summary.dart';
import '../../domain/models/message.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/design.dart';
import '../chat/chat_snack.dart';
import '../common/user_avatar.dart';

/// شيت «معلومات الرسالة»: مين بعت، امتى، نوعها، وحجمها لو ميديا،
/// وزر «احتفظ بالرسالة» / «شيلها من المحفوظات».
///
/// واتساب بيحط التفاصيل دي في شيت من تحت مش شاشة كاملة، والزر الوحيد
/// اللي فيه فعل على الرسالة هو الحفظ. الأرقام كلها من توكنز التطبيق
/// ([Space] / [Radii] / [Sizes]) — مفيش رقم مكتوب هنا.
Future<void> showMessageInfoSheet({
  required BuildContext context,
  required ChatMessage message,
  required ChatRepository repository,
  required ChatSummary chat,
  required AppUser me,
  /// حالة التسليم المشتقة من نفس دالة الفقاعة ([deliveryStateOf]).
  ///
  /// الشيت كان بيقرا `localStatus` بس، وده بيفضل `sent` للأبد بعد ما
  /// السيرفر يستلم — فالفقاعة تعرض ✓✓ والشيت يقول «اتبعتت». دلوقتي
  /// الاتنين بياخدوا نفس القيمة من نفس المكان.
  DeliveryState? delivery,
}) {
  return showAppSheet<void>(
    context: context,
    backgroundColor: Colors.transparent, // design-lint: ok
    scrollBody: false,
    builder: (BuildContext sheetContext) => _MessageInfoSheet(
      message: message,
      repository: repository,
      chat: chat,
      me: me,
      delivery: delivery,
    ),
  );
}

class _MessageInfoSheet extends StatefulWidget {
  const _MessageInfoSheet({
    required this.message,
    required this.repository,
    required this.chat,
    required this.me,
    this.delivery,
  });

  final ChatMessage message;
  final ChatRepository repository;
  final ChatSummary chat;
  final AppUser me;
  final DeliveryState? delivery;

  @override
  State<_MessageInfoSheet> createState() => _MessageInfoSheetState();
}

class _MessageInfoSheetState extends State<_MessageInfoSheet> {
  /// محفوظة؟ بنقراها من الريبو أول ما الشيت يفتح — الرسالة نفسها مش
  /// شايلة العلامة دي.
  bool? _starred;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadStarred();
  }

  Future<void> _loadStarred() async {
    try {
      final List<ChatMessage> saved =
          await widget.repository.myStarredMessages();
      if (!mounted) return;
      setState(() {
        _starred = saved.any((ChatMessage m) => m.id == widget.message.id);
      });
    } on Object catch (_) {
      if (mounted) setState(() => _starred = false);
    }
  }

  Future<void> _toggleStar() async {
    final bool starred = _starred ?? false;
    setState(() => _busy = true);
    try {
      if (starred) {
        await widget.repository.unstarMessage(widget.message.id);
      } else {
        await widget.repository.starMessage(widget.message.id);
      }
      if (!mounted) return;
      setState(() => _starred = !starred);
      showChatSnack(
        context,
        starred ? 'اتشالت من المحفوظات' : 'اتحفظت في المحفوظات',
      );
    } on Object catch (e) {
      if (mounted) {
        showChatSnack(context, AuthService.arabicError(e),
            severity: ChatSnackSeverity.danger);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// نوع الرسالة بالعربي زي واتساب.
  String get _typeLabel {
    final ChatMessage m = widget.message;
    if (m.isDeleted) return kDeletedMessageText;
    if (m.isImage) return 'صورة';
    if (m.isVoice) return 'رسالة صوتية';
    if (m.isVideo) return 'فيديو';
    if (m.isFile) return 'ملف';
    if (m.type == 'sticker') return 'ملصق';
    if (m.isPoll) return 'استطلاع رأي';
    if (m.type == 'location') return 'موقع';
    if (m.type == 'contact') return 'جهة اتصال';
    return 'نص';
  }

  /// الحجم بصيغة واتساب: «١٢٣ كيلوبايت» / «٢.٤ ميجابايت».
  String get _sizeLabel {
    final int bytes = widget.message.attachmentSize;
    if (bytes <= 0) return '';
    final double kb = bytes / 1024;
    if (kb < 1024) return '${Ar.number(kb.round())} كيلوبايت';
    final double mb = kb / 1024;
    return '${Ar.number(double.parse(mb.toStringAsFixed(1)))} ميجابايت';
  }

  /// «الأحد، ٢٠ ديسمبر ٢٠٢٦، ١٠:٣٠ ص» — اليوم الكامل مش «اليوم/أمس»
  /// لأن الشيت ده للتفاصيل الدقيقة.
  String get _whenLabel {
    final DateTime at = widget.message.createdAt.toLocal();
    return '${Ar.dayLabel(at)}، ${Ar.date(at)}، ${Ar.clock12(at)}';
  }

  /// نفس [DeliveryState] اللي الفقاعة بترسم منها العلامة، بترجمة عربية.
  String get _statusLabel {
    final ChatMessage m = widget.message;
    if (m.senderId != widget.me.id) return 'تم الاستلام';
    final DeliveryState state = widget.delivery ??
        deliveryStateOf(
          localStatus: m.localStatus,
          seq: m.seq,
          // من غير سقوف (الشيت اتفتح لوحده في تست أو من مكان تاني):
          // أقل حالة معروفة، مش «اتقرت» بالغلط.
          deliveredCeiling: 0,
          readCeiling: 0,
        );
    return switch (state) {
      DeliveryState.pending => 'بيتبعت',
      DeliveryState.failed => 'فشل الإرسال',
      DeliveryState.unknown => 'مش معروف',
      DeliveryState.sent => 'اتبعتت',
      DeliveryState.delivered => 'اتسلّمت',
      DeliveryState.read => 'اتقرت',
    };
  }

  String get _senderName => widget.message.senderId == widget.me.id
      ? 'انت'
      : widget.chat.nameOf(widget.message.senderId);

  @override
  Widget build(BuildContext context) {
    final bool starred = _starred ?? false;
    return RsBottomSheetFrame(
      title: 'معلومات الرسالة',
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u8),
              child: Row(
                children: <Widget>[
                  UserAvatar(
                    uid: widget.message.senderId == widget.me.id
                        ? null
                        : widget.message.senderId,
                    chatId: widget.chat.isGroup ? widget.chat.id : null,
                    isGroup: widget.chat.isGroup &&
                        widget.message.senderId == widget.me.id,
                    name: _senderName,
                    path: widget.message.senderId == widget.me.id
                        ? null
                        : widget.chat.avatarOf(widget.message.senderId),
                    radius: Sizes.avatarMd / 2,
                  ),
                  const SizedBox(width: Space.u12),
                  Expanded(
                    child: Text(
                      _senderName,
                      style: context.typography.bodyStrong,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            RsSection(
              children: <Widget>[
                RsListTile(
                  title: 'الوقت',
                  subtitle: _whenLabel,
                  leadingIcon: Icons.schedule_rounded,
                ),
                RsListTile(
                  title: 'النوع',
                  subtitle: _sizeLabel.isEmpty
                      ? _typeLabel
                      : '$_typeLabel · $_sizeLabel',
                  leadingIcon: Icons.info_outline_rounded,
                ),
                RsListTile(
                  title: 'الحالة',
                  subtitle: _statusLabel,
                  leadingIcon: Icons.done_all_rounded,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(top: Space.u16),
              child: SizedBox(
                height: Space.u48,
                child: AppFilledButton.tonalIcon(
                  key: const Key('message_info_star'),
                  onPressed: _busy ? null : _toggleStar,
                  icon: Icon(
                    starred ? Icons.star : Icons.star_border,
                    size: Sizes.iconSm,
                  ),
                  label: Text(
                    starred ? 'شيلها من المحفوظات' : 'احتفظ بالرسالة',
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
