import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/ar_text.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../domain/models/message.dart';
import '../../theme/app_theme.dart';
import '../../design/widgets/app_empty_state.dart';
import 'cached_media_image.dart';
import '../common/highlighted_text.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';

/// ورقة البحث داخل المحادثة: تكتب، تشوف النتايج، تدوس على واحدة.
class SearchMessagesSheet extends StatefulWidget {
  const SearchMessagesSheet({
    super.key,
    required this.repository,
    required this.chatId,
    this.localMessages = const <ChatMessage>[],
    this.senderNameOf,
    this.myId,
  });

  final ChatRepository repository;
  final String chatId;

  /// الرسايل المحمّلة للمحادثة (اللي على الشاشة دلوقتي).
  ///
  /// البحث المحلي فيها بيرجّع نتايج في نفس اللحظة قبل ما السيرفر يرد،
  /// وبيعوّض أي مطابقة قديمة السيرفر ما رجّعهاش. من غيرها المستخدم بيستنى
  /// نداء شبكة كامل عشان يشوف حاجة هو شايفها أصلًا.
  final List<ChatMessage> localMessages;

  /// اسم المرسل من المحادثة نفسها (`chat.nameOf`). من غيرها فلتر المرسل
  /// بيعرض معرّفات، والمستخدم مش عارف مين ده.
  final String Function(String senderId)? senderNameOf;

  /// معرّف المستخدم الحالي — عشان فلتر المرسل يقول «انت» بدل اسمه.
  final String? myId;

  @override
  State<SearchMessagesSheet> createState() => _SearchMessagesSheetState();
}

class _SearchMessagesSheetState extends State<SearchMessagesSheet> {
  final TextEditingController _query = TextEditingController();
  Timer? _debounce;

  /// فلتر النوع: null = الكل. بيفلتر النتايج، ولو مفيش كلمة مكتوبة
  /// بيعرض وسايط المحادثة من النوع ده.
  String? _type;

  /// فلتر المرسل: null = الكل. في الجروبات بس بيبان.
  String? _senderId;

  /// فلتر التاريخ: عدد أيام للخلف. null = الكل.
  int? _days;

  /// آخر استعلام اتبعت — أي رد مش بتاعه بيترمي.
  String _activeQuery = '';
  List<ChatMessage> _results = const <ChatMessage>[];
  bool _busy = false;
  String? _error;

  /// عدد النتايج المطلوبة من السيرفر: بيزيد ٥٠ مع كل «حمّل أكتر».
  ///
  /// من غيرها البحث كان بيقف عند أول ٥٠ نتيجة ومفيش طريقة تشوف اللي
  /// بعدهم (والمستودع مفيهوش offset، فالزيادة في الـlimit هي الطريق).
  int _limit = 50;

  /// آخر صفحة من السيرفر جابت العدد الكامل؟ يعني فيه احتمال نتايج أكتر.
  bool _serverHasMore = false;

  /// سقف اللي الدالة بتقبله في نداء واحد (`search_messages_in_chat`:
  /// `least(greatest(p_limit,1),100)`). فوق كده النداء بيرجع نفس الصفحة،
  /// فالزرار كان بيختفي بعد أول ضغطة بدل ما يجيب حاجة.
  static const int _serverLimitCap = 100;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(value)); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  }

  /// بيفلتر رسالة على النوع المختار.
  bool _matchesType(ChatMessage m) {
    switch (_type) {
      case 'text':
        return !m.isImage && !m.isVideo && !m.isVoice && !m.isFile;
      case 'image':
        return m.isImage;
      case 'video':
        return m.isVideo;
      case 'file':
        return m.isFile && !m.isVideo;
      case 'voice':
        return m.isVoice;
      default:
        return true;
    }
  }

  /// كل الفلاتر مع بعض: النوع + المرسل + التاريخ.
  ///
  /// التاريخ محسوب من `now` وقت الفلترة، مش مخزّن: لو خزّنّا الحد وقت
  /// فتح الورقة، نتيجة قديمة كانت هتفضل ظاهرة بعد ما اليوم يخلص.
  bool _matchesFilters(ChatMessage m, {DateTime? now}) {
    if (!_matchesType(m)) return false;
    if (_senderId != null && m.senderId != _senderId) return false;
    if (_days != null) {
      final cut = (now ?? DateTime.now()).subtract(Duration(days: _days!));
      if (m.createdAt.toLocal().isBefore(cut)) return false;
    }
    return true;
  }

  /// المرسلون اللي ليهم رسايل محمّلة، بالاسم. لو أكتر من واحد
  /// (جروب) الفلتر بيبان.
  Map<String, String> get _senders {
    final out = <String, String>{};
    for (final m in widget.localMessages) {
      if (m.senderId.isEmpty) continue;
      out.putIfAbsent(
        m.senderId,
        () => m.senderId == widget.myId
            ? 'انت'
            : (widget.senderNameOf?.call(m.senderId) ?? m.senderId),
      );
    }
    return out;
  }

  Future<void> _run(String value) async {
    final text = value.trim();
    if (text.isEmpty && _type == null) {
      if (mounted) {
        setState(() {
          _results = const <ChatMessage>[];
          _error = null;
          _busy = false;
        });
      }
      return;
    }
    // كل نتيجة بترتبط بالاستعلام اللي جابها: لو المستخدم كتب حاجة تانية
    // قبل ما الرد يوصل، الرد القديم بيترمي. من غير كده نتيجة قديمة (فاضية
    // غالبًا) كانت بتكتب فوق نتيجة صح، والبحث كان بيقول «مفيش» وهو غلط.
    _activeQuery = text;
    // المحلي الأول: نفس اللحظة، من غير شبكة.
    final local = _searchLocal(text);
    setState(() {
      _results = local;
      _busy = true;
      _error = null;
    });
    try {
      // مفيش كلمة + نوع مختار = تصفّح وسايط المحادثة من النوع ده.
      // البحث النصي مش بيلاقي صورة من غير تعليق، فده الطريق التاني.
      final found = text.isEmpty
          ? await widget.repository.chatMediaMessages(chatId: widget.chatId)
          : await widget.repository.searchMessages(
              chatId: widget.chatId,
              query: text,
              // فلتر التاريخ بيقصّ من برّه، فبنطلب أكتر عشان ما نرجعش
              // «مفيش نتايج» ونتايج الفترة موجودة بعد أول ٥٠.
              limit: _days == null ? _limit : math.max(_limit, 200),
            );
      if (!mounted || _activeQuery != text) return;
      setState(() {
        // الاتنين: دمج النتايج المحلية مع نتايج السيرفر، وبعدها فلترة النوع.
        // الفلتر قبل القص: قبل كده كنا بنقصّ على الـlimit وبعدين نفلتر،
        // فلو أول ٥٠ نتيجة كلها بره الفلتر الشاشة تقول «مفيش نتايج» وفي
        // نتايج مطابقة بعدهم.
        _results = _merge(
          local.where(_matchesFilters).toList(),
          found.where(_matchesFilters).toList(),
          limit: _limit,
        );
        // صفحة كاملة = فيه احتمال نتايج بعدها. السقف بتاع السيرفر ١٠٠،
        // فمن غير ما نحسبه الزرار بيفضل ظاهر وهو مش قادر يجيب حاجة.
        _serverHasMore = found.length >=
            math.min(_days == null ? _limit : 200, _serverLimitCap);
        _busy = false;
      });
    } catch (e) {
      if (!mounted || _activeQuery != text) return;
      setState(() {
        _busy = false;
        // لو عندنا نتايج محلية، الخطأ مش مهم للمستخدم — النتايج ظاهرة.
        _error = local.isEmpty ? AuthService.arabicError(e) : null;
      });
    }
  }

  /// بحث في الرسايل المحمّلة. المطابقة على النص المطبَّع، فـ«احمد» بيلاقي
  /// «أحمد»، و«2024» بيلاقي «٢٠٢٤».
  List<ChatMessage> _searchLocal(String text) {
    final query = text.trim();
    // استعلام فاضي = مفيش بحث نصي. `ArText.matches` بتقول «كل كلمات
    // الاستعلام موجودة»، وكلمات مفيش = صح لكل رسالة، فالبحث الفاضي كان
    // بيرجّع كل الرسايل المحمّلة (ومن غير فلتر النوع كمان).
    if (query.isEmpty) return const <ChatMessage>[];
    final found = <ChatMessage>[
      for (final m in widget.localMessages)
        if (!m.isDeleted && _matchesFilters(m) && ArText.matches(m.content, query))
          m,
    ];
    found.sort((a, b) => b.seq.compareTo(a.seq));
    return found.take(_limit).toList();
  }

  /// دمج المحلي مع السيرفر: الرسالة الواحدة تظهر مرة واحدة، والأحدث فوق.
  static List<ChatMessage> _merge(
    List<ChatMessage> local,
    List<ChatMessage> remote, {
    int limit = 50,
  }) {
    final byId = <String, ChatMessage>{};
    for (final m in remote) {
      byId[m.id] = m;
    }
    for (final m in local) {
      // النسخة المحلية هي أحدث حالة (بتتحدّث مع كل تعديل على الشاشة).
      byId.putIfAbsent(m.id, () => m);
    }
    final merged = byId.values.toList()
      ..sort((a, b) => b.seq.compareTo(a.seq));
    // السقف هو اللي اتطلب، مش ٥٠ ثابتة: قبل كده «حمّل نتايج أكتر» كان
    // بيزوّد الـlimit والسيرفر يرجّع أكتر، والدمج يقصّ عند ٥٠ تاني.
    return merged.take(limit).toList();
  }

  /// مقاس مصغّرة النتيجة (نفس مقاس أفاتار الصف).
  static const double _thumbSize = 44; // design-lint: ok (مصغّرة نتيجة بحث)

  /// مصغّرة نتيجة ميديا: الفيديو بمصغرته، والصورة بصورتها (أو مصغرتها).
  /// ميديا من غير مسار (رسالة قديمة) بتاخد أيقونة نوعها بدل فراغ.
  Widget? _resultThumb(ChatMessage m) {
    final bool media = m.isImage || m.isVideo || m.isVoice || m.isFile;
    if (!media) return null;
    final String? source = m.thumbnailPath ?? m.attachmentPath;
    if (source == null || source.isEmpty) {
      return SizedBox(
        width: _thumbSize,
        height: _thumbSize,
        child: Icon(
          m.isImage
              ? Icons.image_outlined
              : m.isVideo
                  ? Icons.videocam_outlined
                  : m.isVoice
                      ? Icons.mic_none_rounded
                      : Icons.insert_drive_file_outlined,
          size: Sizes.iconMd,
          color: context.colors.textSecondary,
        ),
      );
    }
    return ClipRRect(
      key: ValueKey<String>('search-thumb-${m.id}'),
      borderRadius: BorderRadius.circular(Radii.r8),
      child: CachedMediaImage(
        path: source,
        width: _thumbSize,
        height: _thumbSize,
        fit: BoxFit.cover,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final texts = context.texts;
    // الارتفاع من **الباقي** بعد الكيبورد: قبل كده كان ٧٠٪ من طول الشاشة
    // + حشوة بسماكة الكيبورد تحته، فالشيت كان بيطلع أطول من الشاشة واللي
    // في آخره — زرار «حمّل نتايج أكتر» — بيقع ورا الكيبورد.
    final double available = math.min(
      media.size.height,
      math.max(240, media.size.height - media.viewInsets.bottom),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: available * 0.7,
        child: Column(
          children: [
            // حقل بحث pill بارتفاع 40 زي شاشة البحث في مواصفات التصميم.
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.spacing.lg,
                context.spacing.md,
                context.spacing.lg,
                context.spacing.sm,
              ),
              child: TextField(
                controller: _query,
                autofocus: true,
                onChanged: _onChanged,
                style: texts.bodyLarge,
                decoration: InputDecoration(
                  hintText: 'دوّر في الرسايل',
                  // كلمة إرشادية جوه الحقل، نص معلوماتي، مش عنصر معطّل.
                  hintStyle: texts.bodyLarge?.copyWith(color: context.colors.textSecondary),
                  prefixIcon: Icon(Icons.search, color: context.colors.textSecondary),
                  filled: true,
                  fillColor: context.colors.card,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: context.spacing.md,
                    vertical: context.spacing.md,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(context.radii.pill),
                    borderSide: BorderSide(color: context.colors.primary),
                  ),
                ),
              ),
            ),
            // فلاتر النوع: بحث في الوسائط من غير كلمة مكتوبة.
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.spacing.lg,
                0,
                context.spacing.lg,
                context.spacing.sm,
              ),
              child: Wrap(
                spacing: context.spacing.xs,
                runSpacing: context.spacing.xs,
                children: <Widget>[
                  for (final entry in <String?, String>{
                    null: 'الكل',
                    'text': 'نص',
                    'image': 'صور',
                    'video': 'فيديو',
                    'file': 'ملفات',
                    'voice': 'صوت',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _type == entry.key,
                      onSelected: (_) {
                        setState(() => _type = entry.key);
                        unawaited(_run(_query.text));
                      },
                    ),
                ],
              ),
            ),
            // فلتر الوقت: سطر لوحده، ٤ شيبس بارتفاع مضغوط.
            // الـAPK (`0x7f0e08e8`): مجموعة الشيبس هامشها 16dp على الجنبين
            // وحشوها 8dp فوق وتحت.
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.spacing.lg,
                context.spacing.sm,
                context.spacing.lg,
                context.spacing.sm,
              ),
              child: Wrap(
                spacing: context.spacing.xs,
                runSpacing: context.spacing.xs,
                children: <Widget>[
                  for (final entry in <int?, String>{
                    null: 'أي وقت',
                    1: 'اليوم',
                    7: '٧ أيام',
                    30: '٣٠ يوم',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _days == entry.key,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) {
                        setState(() => _days = entry.key);
                        unawaited(_run(_query.text));
                      },
                    ),
                ],
              ),
            ),
            // فلتر المرسل: في الجروبات بس. في المحادثة الثنائية الاختيار
            // بين طرفين مش فلتر — هو نفس النتيجة.
            if (_senders.length > 1)
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  context.spacing.lg,
                  0,
                  context.spacing.lg,
                  context.spacing.xs,
                ),
                child: Wrap(
                  spacing: context.spacing.xs,
                  runSpacing: context.spacing.xs,
                  children: <Widget>[
                    for (final entry in <String?, String>{
                      null: 'من أي حد',
                      ..._senders,
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: _senderId == entry.key,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          setState(() => _senderId = entry.key);
                          unawaited(_run(_query.text));
                        },
                      ),
                  ],
                ),
              ),
            // حالة واحدة بس في أي لحظة: الهيكل مابيظهرش لو فيه خطأ (كان
            // بيظهر مع رسالة الخطأ ومع «مفيش نتايج» في نفس الشاشة).
            if (_busy && _error == null)
              // المواصفة: 4 صفوف هيكل 64 بدل شريط تحميل رفيع.
              //
              // مرن وبيتسكرول مع نفسه: ٤ صفوف × ٨٤ = ٣٣٦dp ثابتة، والشيت
              // بقى بياخد المساحة الباقية بعد الكيبورد (٣٥٠ على شاشة ٨٠٠)
              // فالهيكل كان بيطفح الشيت بالباقي.
              Flexible(
                flex: 2,
                // ListView مش SingleChildScrollView + Column: الـListView
                // بياخد ارتفاعه من المساحة اللي فاضلة (محدودة) وبيسكرول
                // جواه، ومابيديش المحتوى ارتفاع غير محدود.
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: <Widget>[
                    for (int i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          Space.u16,
                          Space.u10,
                          Space.u16,
                          Space.u10,
                        ),
                        child: Container(
                          height: Space.u64,
                          decoration: BoxDecoration(
                            color: context.colors.skeletonBase,
                            borderRadius: BorderRadius.circular(Radii.r12),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: EdgeInsets.all(context.spacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // المواصفة: الخطأ سطر danger وزر إعادة محاولة.
                    Text(
                      _error!,
                      style: texts.bodySmall?.copyWith(
                        color: context.colors.danger,
                      ),
                    ),
                    SizedBox(height: context.spacing.sm),
                    AppFilledButton(
                      onPressed: () => unawaited(_run(_query.text)),
                      child: const Text('جرّب تاني'),
                    ),
                  ],
                ),
              ),
            Expanded(
              // «مفيش نتايج» بتظهر بس لما البحث خلص فعلًا ونجح: مش وقت
              // التحميل ومش بعد خطأ.
              child: (_busy || _error != null)
                  ? const SizedBox.shrink()
                  : _results.isEmpty
                  ? AppEmptyState(
                      icon: _query.text.trim().isEmpty && _type == null
                          ? Icons.search
                          : Icons.search_off_rounded,
                      title: _query.text.trim().isEmpty && _type == null
                          ? 'دوّر في المحادثة'
                          : 'مفيش نتايج',
                      description: _query.text.trim().isEmpty && _type == null
                          ? 'اكتب كلمة أو جزء من رسالة، أو اختار نوع من فوق '
                              'عشان تشوف وسائط المحادثة.'
                          : _query.text.trim().isEmpty
                              ? 'مفيش حاجة من النوع ده في المحادثة دي.'
                              : 'مفيش رسالة فيها «${_query.text.trim()}». جرّب '
                                  'كلمة أقصر أو جزء منها.',
                    )
                  : ListView.builder(
                      itemCount: _results.length,
                      itemBuilder: (_, index) {
                        final m = _results[index];
                        final local = m.createdAt.toLocal();
                        final clock = Ar.clock(local);
                        // المواصفة: صف النتيجة 68 على الأقل، حشوة H16 V10.
                        // ListTile مفيهاش constraints في 3.50، فبنلفّها في
                        // ConstrainedBox.
                        return ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: Space.u64 + Space.u4,
                          ),
                          child: ListTile(
                          contentPadding:
                              const EdgeInsetsDirectional.fromSTEB(
                            Space.u16,
                            Space.u10,
                            Space.u16,
                            Space.u10,
                          ),
                          // صورة/فيديو: مصغّرة حقيقية بدل سطر «صورة» —
                          // نتيجة الصورة كانت بتظهر نص وتاريخ بس.
                          leading: _resultThumb(m),
                          // الكلمة المطابقة بتتظلل: من غيرها المستخدم مش
                          // عارف ليه النتيجة دي ظهرت.
                          title: HighlightedText(
                            m.content,
                            query: _activeQuery,
                            style: texts.bodyLarge,
                            // المواصفة: التمييز ذهبي.
                            highlightColor: context.colors.accentGoldSubtle,
                            textColor: context.colors.accentGold,
                          ),
                          subtitle: Text(
                            // في الجروب: مين قال الرسالة، بعدين التاريخ.
                            '${_senders.length > 1 ? '${_senders[m.senderId] ?? ''} · ' : ''}'
                            '${Ar.dayMonth(local)} · $clock',
                            style: context.typography.meta.copyWith(
                              color: context.colors.textSecondary,
                              
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(m),
                          ),
                        );
                      },
                    ),
            ),
            // الصفحة اللي جت كاملة معناها إن فيه احتمال نتايج بعدها:
            // زر واحد بيزوّد الـlimit ويعيد السؤال (المستودع مفيهوش
            // offset، فالزيادة في العدد هي الطريق).
            if (_serverHasMore && !_busy && _limit < _serverLimitCap)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16,
                  0,
                  Space.u16,
                  Space.u12,
                ),
                child: TextButton(
                  onPressed: () {
                    setState(() => _limit =
                        math.min(_limit + 50, _serverLimitCap));
                    unawaited(_run(_activeQuery));
                  },
                  child: const Text('حمّل نتايج أكتر'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
