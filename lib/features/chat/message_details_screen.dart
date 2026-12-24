import 'package:flutter/material.dart';

import '../../data/kept_messages.dart';
import '../../data/models/message.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/message_details_tokens.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';

/// تفاصيل الرسالة — زي شاشة واتساب: مين بعت، التاريخ والوقت بالكامل، النوع،
/// الحجم، حالة التسليم، والرد الخاص لو موجود، وزرار «احتفظ بالرسالة».
///
/// أرقام الشاشة من الـAPK: `res/layout/APKTOOL_RENAMED_0x7f0e0f00.xml`
/// (`message_details`): شريط علوي **54dp** بخلفية `message_details_header_background`،
/// والمحتوى تحته بحشوة جانبية **8dp** وسفلية **16dp**.
class MessageDetailsScreen extends StatefulWidget {
  const MessageDetailsScreen({
    super.key,
    required this.message,
    this.senderName = '',
    this.deliveryLabel,
    this.privateReplyTo,
  });

  final ChatMessage message;

  /// اسم المرسل كما هو معروف في الشات.
  final String senderName;

  /// «اتبعتت / اتسلّمت / اتقرت» — بتيجي من الشات اللي عارف الحالة الحقيقية.
  final String? deliveryLabel;

  /// الرد الخاص (reply privately) لو الرسالة جالها رد كده.
  final String? privateReplyTo;

  @override
  State<MessageDetailsScreen> createState() => _MessageDetailsScreenState();
}

class _MessageDetailsScreenState extends State<MessageDetailsScreen> {
  bool _kept = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _kept = KeptMessages.instance.contains(widget.message.id);
  }

  String get _typeLabel {
    final m = widget.message;
    if (m.isImage) return 'صورة';
    if (m.isVideo) return 'فيديو';
    if (m.type == 'voice') return 'رسالة صوتية';
    if (m.type == 'file') return 'ملف';
    if (m.type == 'sticker') return 'ملصق';
    return 'نص';
  }

  String get _sizeLabel {
    final bytes = widget.message.attachmentSize;
    if (bytes <= 0) return '—';
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.digits((bytes / 1024).toStringAsFixed(1))} ك.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  String get _whenLabel {
    final at = widget.message.createdAt.toLocal();
    final date = '${Ar.digits(at.day.toString().padLeft(2, '0'))}/'
        '${Ar.digits(at.month.toString().padLeft(2, '0'))}/'
        '${Ar.digits(at.year.toString())}';
    final time = '${Ar.digits(at.hour.toString().padLeft(2, '0'))}:'
        '${Ar.digits(at.minute.toString().padLeft(2, '0'))}';
    return '$date — $time';
  }

  Future<void> _toggleKeep() async {
    if (_busy) return;
    setState(() => _busy = true);
    final wantKeep = !_kept;
    final ok = wantKeep
        ? await KeptMessages.instance.keep(widget.message.id)
        : await KeptMessages.instance.unkeep(widget.message.id);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _kept = wantKeep;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (wantKeep
                  ? 'الرسالة اتحفظت — مش هتتشال مع اختفاء الرسايل'
                  : 'الرسالة رجعت للحذف مع اختفاء الرسايل')
              : 'مش قادر أحفظ الرسالة دلوقتي',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      appBar: const SettingsAppBar('تفاصيل الرسالة'),
      body: Column(
        children: <Widget>[
          // الشريط العلوي **54dp** من الـAPK: خلفية `message_details_header_background`
          // ورا شريط العنوان، والمحتوى بيبدأ تحته (paddingTop 54dp في الـlayout).
          Container(
            height: MessageDetailsTokens.headerHeight,
            width: double.infinity,
            color: c.card,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u8,
                Space.u8,
                Space.u8,
                Space.u16,
              ),
              children: <Widget>[
                _row(context, 'المرسل', widget.senderName.isEmpty
                    ? widget.message.senderId
                    : widget.senderName),
                _row(context, 'التاريخ والوقت', _whenLabel),
                _row(context, 'النوع', _typeLabel),
                _row(context, 'الحجم', _sizeLabel),
                _row(context, 'الحالة',
                    widget.deliveryLabel ?? 'واصلة'),
                if ((widget.privateReplyTo ?? '').isNotEmpty)
                  _row(context, 'رد خاص', widget.privateReplyTo!),
                const SizedBox(height: Space.u16),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _toggleKeep,
                  icon: Icon(
                    _kept ? Icons.bookmark : Icons.bookmark_border,
                    size: context.sizes.iconSm,
                  ),
                  label: Text(_kept ? 'محتفظ بيها' : 'احتفظ بالرسالة'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: c.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: Space.u8,
        vertical: Space.u12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: MessageDetailsTokens.labelColumn,
            child: Text(
              label,
              style: context.typography.meta.copyWith(color: c.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: context.typography.body.copyWith(color: c.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
