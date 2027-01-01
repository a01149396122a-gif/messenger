import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../domain/models/poll.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_kit.dart';
import '../settings/settings_widgets.dart';

/// شاشة «إنشاء استطلاع رأي» — شاشة كاملة زي واتساب أندرويد.
///
/// العناصر من مرجع التصميم (`wa-design-system`، القسم ص-٢): حقل «السؤال»،
/// حقلين خيارات افتراضيين كل واحد placeholder «إضافة نص»، والخيار الجديد
/// بيتضاف لوحده لما تكتب في الأخير (مش زرار «إضافة خيار»)، ومفتاحين
/// (إجابات متعددة / إخفاء أسماء المصوّتين) ووقت انتهاء اختياري، وزرار إرسال
/// في الهيدر.
///
/// الحدود (نفس حدود القاعدة في patch_172): السؤال لحد ٢٥٥ حرف، من ٢ لـ١٢
/// خيار، كل خيار لحد ١٠٠ حرف، ومفيش خيارين بنفس النص.
class PollCreateScreen extends StatefulWidget {
  const PollCreateScreen({
    super.key,
    required this.repository,
    required this.chatId,
    this.replyTo,
  });

  final ChatRepository repository;
  final String chatId;

  /// الرد على رسالة (اختياري) — الاستطلاع بيتسجل كرد عليها.
  final String? replyTo;

  /// حدود الاستطلاع — مصدر واحد للشاشة والقاعدة.
  static const int maxQuestion = 255;
  static const int maxOption = 100;
  static const int minOptions = 2;
  static const int maxOptions = 12;

  static Route<CreatedPoll?> route({
    required ChatRepository repository,
    required String chatId,
    String? replyTo,
  }) =>
      AppPageRoute<CreatedPoll?>(
        builder: (_) => PollCreateScreen(
          repository: repository,
          chatId: chatId,
          replyTo: replyTo,
        ),
      );

  @override
  State<PollCreateScreen> createState() => _PollCreateScreenState();
}

class _PollCreateScreenState extends State<PollCreateScreen> {
  final TextEditingController _question = TextEditingController();
  final List<TextEditingController> _options = <TextEditingController>[
    TextEditingController(),
    TextEditingController(),
  ];

  bool _allowMultiple = false;
  bool _hideVoters = false;

  /// وقت الانتهاء المختار. null = مفتوح.
  DateTime? _closesAt;

  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final TextEditingController c in _options) {
      c.addListener(_onOptionChanged);
    }
  }

  @override
  void dispose() {
    _question.dispose();
    for (final TextEditingController c in _options) {
      c.removeListener(_onOptionChanged);
      c.dispose();
    }
    super.dispose();
  }

  /// الخيارات المكتوبة فعلًا (بدون الفراغات) — هي اللي بتتبعت.
  List<String> get _filled {
    final List<String> out = <String>[];
    for (final TextEditingController c in _options) {
      final String text = c.text.trim();
      if (text.isNotEmpty) out.add(text);
    }
    return out;
  }

  bool get _hasDuplicate {
    final List<String> values = _filled
        .map((String text) => text.toLowerCase())
        .toList(growable: false);
    return values.toSet().length != values.length;
  }

  bool get _questionTooLong =>
      _question.text.trim().length > PollCreateScreen.maxQuestion;

  bool get _optionTooLong => _filled
      .any((String text) => text.length > PollCreateScreen.maxOption);

  bool get _canSend =>
      !_busy &&
      _question.text.trim().isNotEmpty &&
      !_questionTooLong &&
      !_optionTooLong &&
      !_hasDuplicate &&
      _filled.length >= PollCreateScreen.minOptions &&
      _filled.length <= PollCreateScreen.maxOptions;

  /// الخيار الجديد بيتضاف لوحده لما الأخير يبقى فيه نص — زي واتساب.
  void _onOptionChanged() {
    if (!mounted) return;
    final TextEditingController last = _options.last;
    if (last.text.trim().isNotEmpty &&
        _options.length < PollCreateScreen.maxOptions) {
      final TextEditingController next = TextEditingController()
        ..addListener(_onOptionChanged);
      setState(() => _options.add(next));
      return;
    }
    // إعادة بناء الزرار (مفعّل/مقفول) مع أي كتابة.
    setState(() {});
  }

  void _removeOption(int index) {
    if (_options.length <= PollCreateScreen.minOptions) return;
    final TextEditingController removed = _options.removeAt(index);
    removed.removeListener(_onOptionChanged);
    removed.dispose();
    setState(() {});
  }

  /// وقت الانتهاء: مدد جاهزة بدل منتقي تاريخ (أسرع على الموبايل ومفيش
  /// اعتماد على تعريب المنتقي).
  Future<void> _pickExpiry() async {
    final DateTime now = DateTime.now();
    final int? choice = await showAppSheet<int>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SettingsKitLabel('وقت الانتهاء'),
            SettingsKitCard(
              children: <Widget>[
                for (final (String label, Duration after) in <(String, Duration)>[
                  ('بعد ساعة', const Duration(hours: 1)),
                  ('بعد ٣ ساعات', const Duration(hours: 3)),
                  ('بعد ٢٤ ساعة', const Duration(hours: 24)),
                  ('بعد ٧ أيام', const Duration(days: 7)),
                ])
                  SettingsKitTile(
                    icon: Icons.timer_outlined,
                    title: label,
                    onTap: () => Navigator.of(sheetContext).pop(after.inMinutes),
                  ),
                SettingsKitTile(
                  icon: Icons.close_rounded,
                  title: 'من غير وقت انتهاء',
                  onTap: () => Navigator.of(sheetContext).pop(-1),
                ),
              ],
            ),
            const SizedBox(height: Space.u16),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    setState(() {
      _closesAt = choice < 0 ? null : now.add(Duration(minutes: choice));
    });
  }

  Future<void> _send() async {
    if (!_canSend) return;
    setState(() => _busy = true);
    try {
      final CreatedPoll? created = await widget.repository.createPoll(
        chatId: widget.chatId,
        question: _question.text.trim(),
        options: _filled,
        allowMultiple: _allowMultiple,
        hideVoters: _hideVoters,
        closesAt: _closesAt,
        replyTo: widget.replyTo,
        clientMsgId: newClientMessageId(),
      );
      if (!mounted) return;
      if (created == null) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الاستطلاع ما اتبعتش — جرّب تاني')),
        );
        return;
      }
      Navigator.of(context).pop(created);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AuthService.arabicError(e))),
      );
    }
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: context.typography.body.copyWith(
          fontSize: TypeSizes.s15,
          color: context.colors.textSecondary,
        ),
        contentPadding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u12,
          vertical: Space.u10,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.r8),
          borderSide: BorderSide(color: context.colors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.r8),
          borderSide: BorderSide(color: context.colors.primary),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SettingsAppBar(
        'إنشاء استطلاع رأي',
        actions: <Widget>[
          TextButton(
            onPressed: _canSend ? _send : null,
            child: Text(
              'إرسال',
              style: context.typography.listTitle.copyWith(
                fontSize: TypeSizes.s15,
                color: _canSend
                    ? context.colors.primary
                    : context.colors.textDisabled,
              ),
            ),
          ),
        ],
      ),
      // سكرول عادي مش ListView: الشاشة فورم، ولازم كل الحقول تكون موجودة
      // في الشجرة من الأول (الـListView بيبني الظاهر بس، فحقل تحت الشاشة
      // ما بيتقيّمش ولا بيتفلتر).
      body: SingleChildScrollView(
        padding: const EdgeInsetsDirectional.only(
          start: Space.u16,
          end: Space.u16,
          top: Space.u16,
          bottom: Space.u32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
          TextField(
            controller: _question,
            autofocus: true,
            textInputAction: TextInputAction.next,
            maxLength: PollCreateScreen.maxQuestion,
            onChanged: (_) => setState(() {}),
            style: context.typography.body.copyWith(
              fontSize: TypeSizes.s16,
              color: context.colors.textPrimary,
            ),
            decoration: _fieldDecoration('طرح سؤال').copyWith(
              counterText: '',
            ),
          ),
          const SizedBox(height: Space.u16),
          Text(
            'الخيارات',
            style: context.typography.sectionHeader.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          const SizedBox(height: Space.u8),
          for (int i = 0; i < _options.length; i++)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _options[i],
                      textInputAction: TextInputAction.next,
                      maxLength: PollCreateScreen.maxOption,
                      style: context.typography.body.copyWith(
                        fontSize: TypeSizes.s15,
                        color: context.colors.textPrimary,
                      ),
                      decoration: _fieldDecoration('إضافة نص').copyWith(
                        counterText: '',
                      ),
                    ),
                  ),
                  if (_options.length > PollCreateScreen.minOptions)
                    IconButton(
                      tooltip: 'حذف الخيار',
                      onPressed: _busy ? null : () => _removeOption(i),
                      icon: Icon(
                        Icons.close_rounded,
                        size: Sizes.iconMd,
                        color: context.colors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          if (_options.length >= PollCreateScreen.maxOptions)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: Space.u4),
              child: Text(
                'الحد الأقصى ${Ar.number(PollCreateScreen.maxOptions)} خيار',
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            ),
          const SizedBox(height: Space.u16),
          SettingsKitCard(
            children: <Widget>[
              SettingsKitSwitch(
                icon: Icons.checklist_rounded,
                title: 'السماح بإجابات متعددة',
                subtitle: _allowMultiple
                    ? 'المصوّت يقدر يختار أكتر من خيار'
                    : 'المصوّت يختار خيار واحد بس',
                value: _allowMultiple,
                onChanged: _busy
                    ? null
                    : (bool value) => setState(() => _allowMultiple = value),
              ),
              SettingsKitSwitch(
                icon: Icons.visibility_off_outlined,
                title: 'إخفاء أسماء المصوّتين',
                subtitle: 'الأعداد بتظهر، والأسماء لأ',
                value: _hideVoters,
                onChanged: _busy
                    ? null
                    : (bool value) => setState(() => _hideVoters = value),
              ),
              SettingsKitTile(
                icon: Icons.schedule_rounded,
                title: 'وقت الانتهاء',
                subtitle: _closesAt == null
                    ? 'مفتوح لحد ما تقفله'
                    : '${Ar.date(_closesAt!)} · ${Ar.clock12(_closesAt!)}',
                onTap: _busy ? null : _pickExpiry,
              ),
            ],
          ),
          const SizedBox(height: Space.u16),
          if (_hasDuplicate)
            Text(
              'فيه خيارين بنفس النص — غيّر واحد منهم',
              style: context.typography.subtitle.copyWith(
                color: context.colors.danger,
              ),
            ),
        ],
        ),
      ),
    );
  }
}
