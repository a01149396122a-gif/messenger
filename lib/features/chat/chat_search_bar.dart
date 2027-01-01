import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/ar_text.dart';
import '../../domain/models/message.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';
import '../../design/widgets/app_field.dart';

/// شريط البحث جوه المحادثة — زي `layout/0x7f0e0734.xml` في الـAPK:
/// حقل `search_src_text` بارتفاع 36dp وحشو نص 8dp، وسهمين
/// `search_up`/`search_down` حشو 16dp، ومؤشر 32dp بياخد مكان السهمين
/// وهو بيدوّر.
class ChatSearchBar extends StatelessWidget {
  const ChatSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onClose,
    required this.onUp,
    required this.onDown,
    required this.busy,
    required this.counter,
    required this.hasResults,
    this.onCalendar,
    this.calendarKey,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClose;
  final VoidCallback onUp;
  final VoidCallback onDown;
  final bool busy;

  /// «٣ من ١٧» — أو «مفيش نتايج».
  final String counter;
  final bool hasResults;

  /// زرار التقويم: «الانتقال إلى تاريخ محدد» (م-١/م-٣). null = مفيش زرار.
  final VoidCallback? onCalendar;

  /// مفتاح زرار التقويم — الحوار بيتفتح تحته بالظبط.
  final GlobalKey? calendarKey;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final TextStyle? text = context.texts.bodyLarge;
    return Container(
      color: c.chatBackground,
      padding: EdgeInsetsDirectional.only(
        start: Space.u8,
        end: Space.u8,
        top: Space.u4,
        bottom: Space.u4,
      ),
      child: Row(
        children: <Widget>[
          // رجوع للشات: يقفل البحث ويرجّع الهيدر زي ما كان.
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.arrow_back),
            color: c.secondaryText,
            tooltip: 'إغلاق البحث',
          ),
          Expanded(
            // (م-١): حقل pill ارتفاعه 40، نص 14، أيقونة بحث على البداية،
            // وX جوه الحقل لمسح النص. التركيز بيرسم إطار أخضر 2px.
            child: AppField(
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              hintText: 'دوّر في الرسايل',
              leadingIcon: Icons.search,
              focusRing: true,
              minHeight: WaSearchField.height,
              textStyle: (text ?? const TextStyle()).copyWith(
                fontSize: WaSearchField.chatFontSize,
              ),
              semanticLabel: 'دوّر في الرسايل',
              trailing: ValueListenableBuilder<TextEditingValue>(
                valueListenable: controller,
                builder: (BuildContext context, TextEditingValue value, Widget? _) {
                  if (value.text.isEmpty) return const SizedBox.shrink();
                  return IconButton(
                    icon: const Icon(Icons.cancel),
                    iconSize: Sizes.iconSm,
                    tooltip: 'مسح البحث',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(
                      minWidth: Space.u32,
                      minHeight: Space.u32,
                    ),
                    color: c.secondaryText,
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                  );
                },
              ),
            ),
          ),
          if (onCalendar != null)
            IconButton(
              key: calendarKey,
              onPressed: onCalendar,
              icon: const Icon(Icons.event_outlined),
              color: c.secondaryText,
              tooltip: 'الانتقال إلى تاريخ محدد',
            ),
          if (counter.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.u8),
              child: Text(
                counter,
                style: context.typography.meta.copyWith(color: c.secondaryText),
              ),
            ),
          if (busy)
            // المؤشر 32dp بياخد مكان السهمين بالظبط.
            SizedBox(
              width: Sizes.searchSpinner,
              height: Sizes.searchSpinner,
              child: Padding(
                padding: const EdgeInsets.all(Space.u6),
                child: CircularProgressIndicator(
                  strokeWidth: Sizes.borderWidth * 2,
                  color: context.colors.primary,
                ),
              ),
            )
          else ...<Widget>[
            _arrow(
              context,
              icon: Icons.keyboard_arrow_up,
              tooltip: 'النتيجة اللي فوق',
              onTap: hasResults ? onUp : null,
            ),
            _arrow(
              context,
              icon: Icons.keyboard_arrow_down,
              tooltip: 'النتيجة اللي تحت',
              onTap: hasResults ? onDown : null,
            ),
          ],
        ],
      ),
    );
  }

  Widget _arrow(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    final AppChatColors c = AppChatColors.of(context);
    return IconButton(
      // حشو 16dp زي `search_up`/`search_down` في الـAPK.
      padding: const EdgeInsets.all(Sizes.searchIconPadding),
      constraints: const BoxConstraints(
        minWidth: Sizes.touchTargetMin,
        minHeight: Sizes.touchTargetMin,
      ),
      onPressed: onTap,
      icon: Icon(icon),
      color: onTap == null ? c.secondaryText.withValues(alpha: Opacities.a40) : c.secondaryText,
      tooltip: tooltip,
    );
  }
}

/// فلاتر البحث: مجموعة شيبس واحدة — `layout/0x7f0e08e8.xml` في الـAPK
/// (`filter_chip_group` هامش 16dp على الجنبين وحشو 8dp فوق وتحت).
class ChatSearchFilters extends StatelessWidget {
  const ChatSearchFilters({
    super.key,
    required this.type,
    required this.days,
    required this.senderId,
    required this.senders,
    required this.onType,
    required this.onDays,
    required this.onSender,
    required this.onShowAll,
  });

  final String? type;
  final int? days;
  final String? senderId;

  /// المرسلون بالاسم — في الجروبات بس بيبان الفلتر.
  final Map<String, String> senders;

  final ValueChanged<String?> onType;
  final ValueChanged<int?> onDays;
  final ValueChanged<String?> onSender;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u8,
        Space.u16,
        Space.u8,
      ),
      child: Wrap(
        spacing: Space.u4,
        runSpacing: Space.u4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          for (final entry in <String?, String>{
            null: 'الكل',
            'text': 'نص',
            'image': 'صور',
            'video': 'فيديو',
            'voice': 'صوت',
            'file': 'ملفات',
            // «روابط» مش نوع رسالة في الموديل — الرسالة اللي فيها URL هي
            // رسالة نصية. الفلتر بيمسك اللي جوّه لينكات، زي واتساب.
            'link': 'روابط',
          }.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: type == entry.key,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onType(entry.key),
            ),
          for (final entry in <int?, String>{
            null: 'أي وقت',
            1: 'اليوم',
            7: '٧ أيام',
            30: '٣٠ يوم',
          }.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: days == entry.key,
              visualDensity: VisualDensity.compact,
              onSelected: (_) => onDays(entry.key),
            ),
          if (senders.length > 1)
            for (final entry in <String?, String>{
              null: 'من أي حد',
              ...senders,
            }.entries)
              ChoiceChip(
                label: Text(entry.value),
                selected: senderId == entry.key,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => onSender(entry.key),
              ),
          // القايمة الكاملة تحت الطلب بس — الأساس هو التنقّل بالسهمين.
          TextButton(
            onPressed: onShowAll,
            child: const Text('كل النتايج'),
          ),
        ],
      ),
    );
  }
}

/// قواعد فلترة نتيجة بحث: النوع + الوقت + المرسل. مكان واحد للقواعد
/// عشان الشريط وورقة «كل النتايج» ما يفترقوش.
class ChatSearchFilter {
  const ChatSearchFilter({this.type, this.days, this.senderId});

  final String? type;
  final int? days;
  final String? senderId;

  /// رابط جوه نص الرسالة: http(s) أو www.
  static final RegExp _linkPattern = RegExp(
    r'(https?:\/\/|www\.)\S+',
    caseSensitive: false,
  );

  /// هل الرسالة فيها رابط؟ (مش نوع رسالة، نوع محتوى.)
  static bool hasLink(ChatMessage m) =>
      !m.isDeleted && _linkPattern.hasMatch(m.content);

  /// سطر «مفيش حاجة» لكل شريحة. الشريحة اللي المستخدم مختارها هي اللي بتقول
  /// السبب: «لم يتم العثور على رسائل» على شريحة «روابط» مش بتقول للمستخدم
  /// إنه كان بيدوّر في الروابط بس.
  static String emptyText(String? type) {
    switch (type) {
      case 'text':
        return 'مفيش رسائل نصية';
      case 'image':
        return 'مفيش صور';
      case 'video':
        return 'مفيش فيديوهات';
      case 'voice':
        return 'مفيش رسائل صوتية';
      case 'file':
        return 'مفيش ملفات';
      case 'link':
        return 'مفيش روابط';
      default:
        return 'لم يتم العثور على رسائل';
    }
  }

  bool typeMatches(ChatMessage m) {
    switch (type) {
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
      case 'link':
        return hasLink(m);
      default:
        return true;
    }
  }

  bool matches(ChatMessage m, {DateTime? now}) {
    if (!typeMatches(m)) return false;
    if (senderId != null && m.senderId != senderId) return false;
    if (days != null) {
      final DateTime cut = (now ?? DateTime.now()).subtract(Duration(days: days!));
      if (m.createdAt.toLocal().isBefore(cut)) return false;
    }
    return true;
  }

  /// ترتيب النتايج: الأحدث الأول، ورقم النتيجة اللي بنعرضه للمستخدم
  /// بيتحسب على الترتيب ده.
  static List<ChatMessage> apply(
    Iterable<ChatMessage> all,
    ChatSearchFilter filter, {
    String query = '',
    DateTime? now,
  }) {
    final List<ChatMessage> out = <ChatMessage>[
      for (final ChatMessage m in all)
        if (!m.isDeleted &&
            filter.matches(m, now: now) &&
            (query.trim().isEmpty || ArText.matches(m.content, query)))
          m,
    ]..sort((ChatMessage a, ChatMessage b) => b.seq.compareTo(a.seq));
    return out;
  }
}

/// عدّاد «٣ من ١٧».
String searchCounter(int index, int total) {
  if (total == 0) return 'مفيش نتايج';
  return '${Ar.number(index + 1)} من ${Ar.number(total)}';
}
