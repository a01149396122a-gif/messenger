import 'package:flutter/material.dart';

import '../../../theme/design_tokens.dart';
import '../app_button.dart';
import '../app_card.dart';
import '../app_field.dart';
import '../app_header.dart';
import '../chat_row.dart';
import '../empty_state.dart';
import '../list_section.dart';
import '../message_bubble.dart';

/// معرض واحد لكل مكوّنات المكتبة: كل مكوّن في حالاته (فاتح/غامق، RTL،
/// معطّل/تحميل، مرفقات، شارات) عشان أي حد يشوف الشكل قبل ما يستخدمه.
class DesignGalleryBody extends StatelessWidget {
  const DesignGalleryBody({super.key, this.scrollable = true});

  /// false يعني عمود عادي (للقطة الشاشة اللي بتتصوّر كاملة).
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;

    final sections = <Widget>[
      const _Section(
        title: 'فقاعة الرسالة',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            MessageBubble(
              text: 'السلام عليكم، إزيك؟ وصلتك الهدية؟',
              time: '١٠:١٢',
            ),
            SizedBox(height: Space.u8),
            MessageBubble(
              text: 'وصلت، شكرًا جدًا 🙏',
              isOutgoing: true,
              time: '١٠:١٣',
              status: MessageStatus.read,
            ),
            SizedBox(height: Space.u8),
            MessageBubble(
              text: 'ده الملف اللي طلبته',
              time: '١٠:١٤',
              status: MessageStatus.delivered,
              attachment: MessageAttachment(
                kind: MessageAttachmentKind.file,
                fileName: 'تقرير-الاجتماع.pdf',
                fileSizeLabel: '2.4 MB',
              ),
            ),
            SizedBox(height: Space.u8),
            MessageBubble(
              attachment: MessageAttachment(
                kind: MessageAttachmentKind.voice,
                durationLabel: '0:12',
                progress: 0.4,
              ),
              time: '١٠:١٥',
            ),
            SizedBox(height: Space.u8),
            MessageBubble(
              attachment: MessageAttachment(kind: MessageAttachmentKind.image),
              time: '١٠:١٦',
              status: MessageStatus.sent,
            ),
            SizedBox(height: Space.u8),
            MessageBubble(
              text: 'تمام، هبعتلك التفاصيل',
              senderName: 'منى',
              time: '١٠:١٧',
              quote: MessageQuote(sender: 'عبدالله', text: 'إيه آخر تطورات الشغل؟'),
            ),
          ],
        ),
      ),
      _Section(
        title: 'صف المحادثة',
        child: Column(
          children: <Widget>[
            ChatRow(
              name: 'منى عبد الرحمن',
              preview: 'تمام، هبعتلك التفاصيل',
              time: '١٠:١٧',
              unreadCount: 3,
              onTap: () {},
            ),
            ChatRow(
              name: 'شغل - الفريق',
              preview: 'اتبعتت الصور',
              time: '٠٩:٤٠',
              status: MessageStatus.read,
              isPinned: true,
              onTap: () {},
            ),
            ChatRow(
              name: 'أحمد',
              preview: 'هكلمك بعدين',
              time: 'أمس',
              isMuted: true,
              unreadCount: 128,
              onTap: () {},
            ),
          ],
        ),
      ),
      _Section(
        title: 'الكارت',
        child: Column(
          children: <Widget>[
            AppCard(
              title: 'الملف الشخصي',
              subtitle: 'الاسم والصورة والحالة',
              trailing: Icon(Icons.chevron_right, size: Sizes.iconMd,
                  color: tokens.textSecondary, textDirection: TextDirection.rtl),
              child: Text(
                'آخر تحديث: النهارده',
                style: context.typography.caption.copyWith(color: tokens.textSecondary),
              ),
            ),
            const SizedBox(height: Space.u12),
            AppCard(
              title: 'تنبيه',
              subtitle: 'في رسايل لسه بتبعت',
              accent: tokens.danger,
              onTap: () {},
            ),
          ],
        ),
      ),
      _Section(
        title: 'الزرار',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppButton(label: 'إرسال', onPressed: () {}),
            const SizedBox(height: Space.u8),
            AppButton(
              label: 'إلغاء',
              variant: AppButtonVariant.outlined,
              onPressed: () {},
            ),
            const SizedBox(height: Space.u8),
            AppButton(
              label: 'تخطي',
              variant: AppButtonVariant.text,
              onPressed: () {},
            ),
            const SizedBox(height: Space.u8),
            const AppButton(label: 'معطّل'),
            const SizedBox(height: Space.u8),
            const AppButton(label: 'بيبعت', loading: true, onPressed: _noop),
          ],
        ),
      ),
      const _Section(
        title: 'الحقل',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AppField(hintText: 'اكتب رسالة', leadingIcon: Icons.search),
            SizedBox(height: Space.u8),
            AppField(
              hintText: 'كلمة السر',
              leadingIcon: Icons.lock_outline,
              obscureText: true,
            ),
            SizedBox(height: Space.u8),
            AppField(
              hintText: 'رقم الموبايل',
              leadingIcon: Icons.phone_outlined,
              errorText: 'الرقم مش صح',
            ),
          ],
        ),
      ),
      _Section(
        title: 'الهيدر',
        child: Column(
          children: <Widget>[
            AppHeader(
              title: 'منى عبد الرحمن',
              subtitle: 'متصل الآن',
              isOnline: true,
              initials: 'م',
              onBack: () {},
              actions: <AppHeaderAction>[
                AppHeaderAction(
                  icon: Icons.call_outlined,
                  onPressed: () {},
                  tooltip: 'اتصال',
                ),
                AppHeaderAction(
                  icon: Icons.more_vert,
                  onPressed: () {},
                  tooltip: 'المزيد',
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            AppHeader(
              title: 'المحادثات',
              onBack: () {},
              actions: <AppHeaderAction>[
                AppHeaderAction(
                  icon: Icons.search,
                  onPressed: () {},
                  tooltip: 'بحث',
                ),
              ],
            ),
            const SizedBox(height: Space.u8),
            const AppHeader(title: 'الإعدادات'),
          ],
        ),
      ),
      _Section(
        title: 'الحالة الفاضية',
        child: SizedBox(
          height: Space.u140 + Space.u108,
          child: EmptyState(
            icon: Icons.chat_bubble_outline,
            title: 'مفيش محادثات لسه',
            description: 'ابدأ محادثة جديدة وهتلاقي كل رسايلك هنا.',
            actionLabel: 'محادثة جديدة',
            onAction: () async {},
          ),
        ),
      ),
      _Section(
        title: 'مجموعة بنود',
        child: ListSection(
          title: 'الإعدادات',
          actionLabel: 'عرض الكل',
          onAction: () async {},
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('الحساب'),
              trailing: const Icon(Icons.chevron_right, textDirection: TextDirection.rtl),
              onTap: () {},
            ),
            ListTile(
              leading: const Icon(Icons.lock_outline),
              title: const Text('الخصوصية'),
              trailing: const Icon(Icons.chevron_right, textDirection: TextDirection.rtl),
              onTap: () {},
            ),
          ],
        ),
      ),
    ];

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sections,
    );

    return scrollable
        ? ListView(
            padding: const EdgeInsets.all(Space.u16),
            children: <Widget>[content],
          )
        : Padding(padding: const EdgeInsets.all(Space.u16), child: content);
  }
}

void _noop() {}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;

    return Padding(
      padding: const EdgeInsets.only(bottom: Space.u24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(bottom: Space.u8),
            child: Text(
              title,
              style: context.typography.sectionHeader.copyWith(
                color: tokens.textSecondary,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// صفحة المعرض الكاملة: هيدر + كل المكوّنات.
class DesignGalleryPage extends StatelessWidget {
  const DesignGalleryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppHeader(title: 'معرض المكوّنات', onBack: () {}),
      body: const DesignGalleryBody(),
    );
  }
}
