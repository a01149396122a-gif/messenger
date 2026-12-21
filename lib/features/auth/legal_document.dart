import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// نص قانوني داخل التطبيق: عنوان + أقسام، وبيتعرض في شيت قابل للقراءة.
class LegalDocument {
  const LegalDocument({
    required this.title,
    required this.version,
    required this.updatedLabel,
    required this.sections,
    this.draft = false,
  });

  final String title;
  final String version;
  final String updatedLabel;
  final List<LegalSection> sections;

  /// مسودة داخلية: بتتعرض بعلامة واضحة لحد ما صاحب المشروع يراجعها.
  final bool draft;
}

class LegalSection {
  const LegalSection({required this.heading, required this.body});
  final String heading;
  final String body;
}

const String legalDraftNotice =
    'مسودة — محتاجة مراجعة صاحب المشروع قبل النشر';

/// الشروط: بتقول الحقيقة عن التطبيق الحالي، مش وعود تسويقية.
const LegalDocument draftTerms = LegalDocument(
  title: 'شروط الاستخدام',
  version: '0.1',
  updatedLabel: 'ديسمبر ٢٠٢٦',
  draft: true,
  sections: <LegalSection>[
    LegalSection(
      heading: 'إيه اللي بيتخزن',
      body: 'رقم الموبايل (بصمة مش الرقم نفسه)، الاسم الظاهر، اسم المستخدم، '
          'النبذة، الصور والرسايل اللي بتبعتها، ووقت آخر ظهور.',
    ),
    LegalSection(
      heading: 'فين البيانات',
      body: 'على Supabase — سيرفراتها برّه مصر. والصور والفيديو والفويس '
          'متخزنة على خدمة تخزين سحابي منفصلة.',
    ),
    LegalSection(
      heading: 'مين يقدر يشوف إيه',
      body: 'رسايلك بتوصل للشخص اللي بتبعتها له بس. الصور بتتفتح للي عنده '
          'الرابط المؤقت بتاعها. آخر ظهورك وصورتك ونبذتك بيتحددوا من إعدادات '
          'الخصوصية: الكل، أصحابي، أو محدش.',
    ),
    LegalSection(
      heading: 'مفيش بيع بيانات',
      body: 'بياناتك مش بتتباع ولا بتتشارك مع جهات إعلانات، ومفيش إعلانات '
          'داخل التطبيق.',
    ),
    LegalSection(
      heading: 'مسح الحساب',
      body: 'من الإعدادات ← حذف حسابي. الحذف نهائي: الرسايل والصور والملف '
          'الشخصي بتتشال ومش بيرجعوا.',
    ),
    LegalSection(
      heading: 'التطبيق تحت التطوير',
      body: 'دي مش نسخة نهائية. بعض الميزات لسه بتتضاف، وممكن يحصل انقطاع '
          'أو خطأ. لو حصلت مشكلة كلّمنا من شاشة المساعدة.',
    ),
  ],
);

/// سياسة الخصوصية: نفس الحقائق بس بتركيز على البيانات.
const LegalDocument draftPrivacy = LegalDocument(
  title: 'سياسة الخصوصية',
  version: '0.1',
  updatedLabel: 'ديسمبر ٢٠٢٦',
  draft: true,
  sections: <LegalSection>[
    LegalSection(
      heading: 'البيانات اللي بنجمعها',
      body: 'الاسم، اسم المستخدم، النبذة، صورة البروفايل، بصمة رقم الموبايل، '
          'الرسايل والوسائط اللي بتبعتها، وحالة آخر ظهور.',
    ),
    LegalSection(
      heading: 'ليه بنجمعها',
      body: 'عشان تسجل دخول، تلاقي أصحابك، وتبعت وتستقبل الرسايل. مفيش '
          'استخدام تاني للبيانات.',
    ),
    LegalSection(
      heading: 'مين بيشوفها',
      body: 'انت، والشخص اللي بتبعتله. إعدادات الخصوصية هي اللي بتحدد '
          'آخر ظهورك وصورتك ونبذتك مين يشوفهم.',
    ),
    LegalSection(
      heading: 'الأذونات',
      body: 'الميكروفون للفويس، الصور للصور، والإشعارات للنغمة والمعاينة. '
          'كل إذن بيتطلب وقت استخدامه، وتقدر تقفله من إعدادات الجهاز.',
    ),
    LegalSection(
      heading: 'مدة الحفظ',
      body: 'البيانات بتفضل لحد ما تمسح حسابك. الحذف نهائي ومفيش نسخة '
          'احتياطية بترجع.',
    ),
    LegalSection(
      heading: 'حقوقك',
      body: 'تقدر تعدّل اسمك ونبذتك وصورتك في أي وقت، وتقدر تمسح حسابك '
          'بالكامل من الإعدادات.',
    ),
  ],
);

Future<void> showLegalDocumentSheet(
  BuildContext context, {
  required LegalDocument document,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.86,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            controller: controller,
            padding: EdgeInsetsDirectional.fromSTEB(
              context.tokens.spacing.xl,
              0,
              context.tokens.spacing.xl,
              context.tokens.spacing.xl,
            ),
            children: <Widget>[
              Text(document.title, style: context.texts.titleLarge),
              SizedBox(height: context.tokens.spacing.xs),
              Text(
                'الإصدار ${document.version} — آخر تحديث ${document.updatedLabel}',
                style: context.texts.bodySmall,
              ),
              if (document.draft) ...<Widget>[
                SizedBox(height: context.tokens.spacing.md),
                Container(
                  padding: EdgeInsets.all(context.tokens.spacing.md),
                  decoration: BoxDecoration(
                    color: context.tokens.surfaceSubtle,
                    borderRadius:
                        BorderRadius.circular(context.tokens.radii.md),
                    border: Border.all(color: context.tokens.border),
                  ),
                  child: Text(
                    legalDraftNotice,
                    style: context.texts.bodySmall
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
              for (final section in document.sections) ...<Widget>[
                SizedBox(height: context.tokens.spacing.lg),
                Text(section.heading, style: context.texts.titleSmall),
                SizedBox(height: context.tokens.spacing.xs),
                Text(
                  section.body,
                  style: context.texts.bodyMedium?.copyWith(height: 1.6),
                ),
              ],
              SizedBox(height: context.tokens.spacing.xl),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: const Text('تمام'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
