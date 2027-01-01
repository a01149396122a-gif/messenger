import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
// MaxLengthEnforcement: من services، ومش مُصدَّر من material.
import 'package:flutter/services.dart'
    show MaxLengthEnforcement, TextInputFormatter;

import '../../core/flags/feature_flags.dart';
import '../../core/settings/app_settings_store.dart';
import '../../data/message_limits.dart';
import '../../data/voice_service.dart';
import '../../fx/laser_progress_bar.dart';
import '../../fx/living_border.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/camera_glyph.dart';
import '../../design/widgets/design.dart';
import 'emoji_text_replacement.dart';
import 'voice/voice_composer_widgets.dart';
import 'widgets/circle_action_button.dart';
import 'voice/voice_record_controller.dart';

/// شريط الكتابة: حقل كبسولة فيه الإيموجي يمين والمرفقات شمال، وزر دائري
/// واحد برّه على الشمال (مايك لما الحقل فاضي، إرسال أول ما يكتب حرف)،
/// وشريط التسجيل لما المستخدم يسجّل، والشريط بيحترم مساحة الأمان تحت.
///
/// ودجت عرض بس: الكونترولر والفوكس والأفعال كلها جاية من الشات كمعاملات.
/// التنسيق (مين يظهر: قارئ / تسجيل / كتابة) هنا، والقرارات في الشات.
/// مفتاح الإدخال بيبعت؟ الإعداد واحد على كل الأسطح (`chat.enter_sends`
/// في [AppSettingsStore]) — زي واتساب: المفتاح في «المحادثات» بيحكم على
/// الويب زي الموبايل. الافتراضي بس هو اللي بيفرق: الويب بيبدأ مفتوح
/// والموبايل مقفول (`defaultEnterSends`).
///
/// `webDefault` فضل للتجبرة (الاختبارات): أي نداء بيمرّر `true` بيبعت
/// بـEnter مهما كان الإعداد.
bool enterSendsEnabled({required bool webDefault}) =>
    webDefault || AppSettingsStore.instance.enterSends.value;

/// مقاسات الشريط الموحّدة لكل العروض.
///
/// كان فيه تفريع «ضيق/واسع» عند ٣٦٠: الضيق بيصغّر والواسع لأ. عمل فخّين:
/// (١) `width < 360` خلّى شاشة ٣٦٠ بالظبط تاخد قواعد الواسع فطلعت أضيق من
/// ٣٢٠. (٢) على ٤١٢ كان الحقل ١٠٩px مقابل ١٢٨px على ٣٦٠ — شاشة أكبر بحقل
/// أضيق. دلوقتي مقاس واحد للكل: الحقل بيكبر مع الشاشة، مش بيصغر. الزرار
/// ٤٨ = `Sizes.touchTargetMin` والأيقونة جواه ٢٠، فالشكل بيصغر واللمس لأ.
/// كان ٤٤ (تحت الحد الأدنى في نظام التصميم): اللمس أصغر من ٤٨ مخالفة،
/// مش ذوق. اللي كان بيمنع ٤٨ زمان إنه على ٣٢٠ كان بيسيب للحقل ~٦٦px —
/// الحقل بقى بيكبر مع الشاشة من ساعتها، والمقاس هنا ثابت مش متدرّج.
const double _composerButton = Sizes.touchTargetMin;
const double _composerGlyph = 20;

class ChatComposerBar extends StatelessWidget {
  const ChatComposerBar({
    super.key,
    required this.canWrite,
    this.cannotWriteText,
    required this.recording,
    required this.startingRecording,
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.sideInset,
    required this.enterSends,
    required this.sendingMedia,
    required this.sendingText,
    required this.sendingVoice,
    required this.voiceUnsupported,
    required this.recordingLabel,
    this.recordingSeconds,
    this.recordingLabelBuilder,
    required this.recordingLimitLabel,
    required this.onKeyEvent,
    required this.onChanged,
    required this.onSend,
    required this.onStartRecording,
    required this.onCancelRecording,
    required this.onFinishRecording,
    required this.onOpenStickers,
    required this.onOpenAttachments,
    required this.onOpenCamera,
    this.voice,
  });

  /// المستخدم قارئ في الجروب: مفيش كتابة خالص.
  final bool canWrite;

  /// سبب قفل الكتابة لما يختلف عن «قارئ في الجروب» (مثلًا: محظور).
  final String? cannotWriteText;

  /// شريط التسجيل ظاهر؟
  final bool recording;

  /// طلب الميك شغال (إذن معلّق أو `getUserMedia` لسه ما ردّتش).
  ///
  /// ده مش تسجيل: الشاشة بتقول إن الطلب شغال، ومفيش عدّاد ولا نقطة حمرا
  /// ولا زرار إرسال — عشان ما يبانش إن الصوت بيتسجل وهو لسه ما بدأش.
  final bool startingRecording;

  final TextEditingController controller;
  final FocusNode focusNode;

  /// الحقل عليه فوكس (بحد ذهبي).
  final bool focused;

  /// الفراغ الجانبي اللي بيوسّط عمود المحادثة على الشاشات العريضة.
  final double sideInset;

  /// على الويب: Enter يبعت.
  final bool enterSends;

  final bool sendingMedia;
  final bool sendingText;
  final bool sendingVoice;
  final bool voiceUnsupported;

  /// «بنسجل 0:12».
  final String recordingLabel;

  /// العدّاد الحيّ للتسجيل. لو متحدد، سطر «بنسجل …» هو اللي بيتبني كل
  /// ثانية بدل إعادة بناء الشات كله.
  final ValueListenable<int>? recordingSeconds;

  /// صياغة السطر من العدّاد الحيّ.
  final String Function(int seconds)? recordingLabelBuilder;

  /// «١٠ دقايق بالكتير».
  final String recordingLimitLabel;

  final KeyEventResult Function(FocusNode node, KeyEvent event) onKeyEvent;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;
  final VoidCallback onStartRecording;
  final VoidCallback onCancelRecording;
  final VoidCallback onFinishRecording;
  final VoidCallback onOpenStickers;
  final VoidCallback onOpenAttachments;

  /// زرار الكاميرا بيفتح الكاميرا نفسها، مش شيت المرفقات. قبل كده كان
  /// بينادي onOpenAttachments، فكان بيعمل نفس اللي بيعمله زرار المشبك
  /// تحت أيقونة كاميرا.
  final VoidCallback onOpenCamera;

  /// ماكينة التسجيل السبع حالات (null = السلوك القديم بالضغط).
  ///
  /// لما تبقى موجودة، المضيف الثابت [VoiceRecordHost] هو اللي بيستقبل اللمس،
  /// والمايك بيبقى رسم بس (من غير `onTap`)، وشريط التسجيل بيتغذى من حالة
  /// الماكينة بدل أعلام الشاشة.
  final VoiceRecordController? voice;

  @override
  Widget build(BuildContext context) {
    final Widget bar = _buildBar(context);
    final VoiceRecordController? voice = this.voice;
    if (voice == null) return bar;
    // The host stays mounted; only mic arming changes when text appears.
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (BuildContext context, TextEditingValue value, Widget? _) =>
          VoiceRecordHost(
        controller: voice,
        recordingEnabled: value.text.trim().isEmpty,
        child: bar,
      ),
    );
  }

  Widget _buildBar(BuildContext context) {
    final VoiceRecordController? voice = this.voice;
    if (voice != null) {
      return AnimatedBuilder(
        animation: voice,
        builder: (BuildContext context, Widget? _) {
          final VoiceRecordState state = voice.state;
          if (state != VoiceRecordState.idle) {
            return _voiceBar(context, voice);
          }
          return _inputBar(context, voice);
        },
      );
    }
    return _inputBar(context, null);
  }

  Widget _inputBar(BuildContext context, VoiceRecordController? voice) {
    final c = AppChatColors.of(context);
    if (!canWrite) {
      return Container(
        width: double.infinity,
        color: c.inputBarBg,
        padding: EdgeInsets.symmetric(
          horizontal: Space.u16 + sideInset,
          vertical: Space.u14,
        ),
        child: SafeArea(
          top: false,
          child: Text(
            cannotWriteText ?? 'انت قارئ في المجموعة دي — تقرأ بس.',
            textAlign: TextAlign.center,
            style: context.typography.meta.copyWith(color: c.secondaryText),
          ),
        ),
      );
    }

    if (voice == null && startingRecording) {
      // قبل شريط التسجيل: الطلب لسه معلّق، فالشريط بيقول كده بصراحة.
      return _pendingBar(context);
    }

    if (voice == null && recording) {
      // شريط التسجيل بيتمدّد من ناحية end مع fade (صف ١٧).
      return TweenAnimationBuilder<double>(
        key: const ValueKey<String>('recording-bar-in'),
        tween: Tween<double>(begin: 0, end: 1),
        duration: context.motion.normal,
        curve: context.motion.emphasizedCurve,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.scale(
            scaleX: 0.9 + 0.1 * t,
            alignment: AlignmentDirectional.centerEnd,
            child: child,
          ),
        ),
        child: _recordingBar(context),
      );
    }

    return Container(
      color: c.inputBarBg,
      // نفس حصر عمود المحادثة: الكومبوزر ما يفضلش مفرود على 1280 والرسايل
      // فوقه متوسّطة في النص.
      padding: EdgeInsets.symmetric(
        horizontal: Space.u2 + sideInset,
        vertical: Space.u8,
      ),
      child: SafeArea(
        top: false,
        // كبسولة واحدة: الحقل في النص، والمرفقات والإيموجي على الشمال،
        // والإرسال (ظاهر دايمًا) في آخر الكبسولة؛ برّاها المايك لوحده.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: LivingBorder(
                active: focused,
                color: context.colors.primary,
                radius: Corners.round,
                child: Container(
                  constraints: BoxConstraints(
                    // 48dp من الـAPK (dimen الحقل)، مش مقاس زرار الإرسال.
                    minHeight: _scaled(context, Space.u48, maxFactor: 1.2),
                  ),
                  decoration: BoxDecoration(
                    // لون ثابت حتى مع التركيز: المؤشر يوضح الفوكس من غير صبغة خضراء على الحقل.
                    color: c.inputFieldBg,
                    borderRadius: BorderRadius.circular(Corners.round),
                  ),
                  padding: EdgeInsets.zero,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      // في RTL أول عنصر = يمين الكبسولة: الإيموجي.
                      _icon(
                        context,
                        c,
                        Icons.emoji_emotions_outlined,
                        'ملصقات وإيموجي',
                        onOpenStickers,
                      ),
                      Expanded(
                        // على الويب: Enter يبعت وShift+Enter سطر جديد (زي
                        // واتساب ويب). على الموبايل Enter بيفضل سطر جديد
                        // لأن الكيبورد هو اللي بيحدد.
                        //
                        // CallbackShortcuts مكانش بيلقط الـEnter: حقل متعدد
                        // السطور بيستهلكه الأول وبيحط سطر جديد، فالرسالة
                        // مكانتش بتتبعت. Focus على الحقل بياخد المفتاح قبل
                        // ما يتكتب، والدالة بترجّع handled عشان مفيش سطر
                        // جديد يتضاف بعد الإرسال.
                        child: Focus(
                          onKeyEvent: onKeyEvent,
                          child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: controller,
                            // اتجاه الحقل من أول حرف قوي في اللي المستخدم
                            // كتبه، مش من لغة الواجهة: إنجليزي جوه واجهة
                            // عربية كان بيتحاذى يمين وعلامات الترقيم بتتقلب.
                            // الحقل مش بيتبني تاني من الأب مع كل حرف،
                            // فالـbuilder ده اللي بيسمع الكونترولر.
                            builder: (context, value, _) {
                              final TextDirection dir = _typedDirection(
                                value.text,
                                Directionality.of(context),
                              );
                              // التدقيق الإملائي واستبدال النص برمز تعبيري
                              // بيتقروا من الإعدادات مباشرةً، والقارئ هنا
                              // بيسمع عليهم: من غير الـbuilder ده، تغيير
                              // المفتاح من الإعدادات والرجوع للشات كان
                              // بيسيب الحقل على الحالة القديمة.
                              final Widget field = ListenableBuilder(
                                listenable: Listenable.merge(<Listenable>[
                                  AppSettingsStore.instance.spellCheck,
                                  AppSettingsStore.instance.emojiReplacement,
                                ]),
                                builder: (BuildContext context, _) {
                                  final bool spell = AppSettingsStore
                                      .instance.spellCheck.value;
                                  final bool emoji = AppSettingsStore
                                      .instance.emojiReplacement.value;
                                  return TextField(
                                    // التدقيق الإملائي: مدقّق النظام (أندرويد)
                                    // على النص اللي بيتكتب. بنفعّله بس لو المنصة
                                    // عندها مدقّق فعلاً — Flutter بيرمي خطأ لو
                                    // طلبنا التدقيق ومنصة زي الويب أو سطح المكتب
                                    // ماعندهاش خدمة تدقيق.
                                    spellCheckConfiguration: spell &&
                                            WidgetsBinding
                                                .instance
                                                .platformDispatcher
                                                .nativeSpellCheckServiceDefined
                                        ? const SpellCheckConfiguration()
                                        : null,
                                    // استبدال النص برمز تعبيري: بيحوّل الرموز
                                    // المكتوبة (`:)` `<3`) لإيموجي وقت الكتابة.
                                    inputFormatters: emoji
                                        ? const <TextInputFormatter>[
                                            EmojiTextReplacement()
                                          ]
                                        : const <TextInputFormatter>[],
                                    controller: controller,
                                    focusNode: focusNode,
                                    onChanged: onChanged,
                                    minLines: 1,
                                    // المواصفة: الحقل بيطول لحد u140 وبعدها بيتزحلق
                                    // جوّه بدل ما الكومبوزر ياكل الشاشة.
                                    // 6 أسطر ≈ u140 (نص 17 / ارتفاع 1.37): بعدها
                                    // بيتزحلق جوّه الحقل بدل ما الكومبوزر ياكل الشاشة.
                                    maxLines: 6,
                                    // السقف اللي السيرفر بيفرضه على طول النص
                                    // (`kMaxMessageChars`).
                                    maxLength: kMaxMessageChars,
                                    // الإدخال نفسه بيتوقف عند السقف: لصق ١٠٠٠٠ حرف
                                    // كان بيدخل كله ويقفل الإرسال، والمستخدم يلاقي
                                    // نفسه محبوس يمسح ٦٠٠٠ حرف بإيده. `enforced`
                                    // بيقصّ اللصق عند الحد بدل ما يرفضه كله.
                                    maxLengthEnforcement:
                                        MaxLengthEnforcement.enforced,
                                    // العدّاد الافتراضي بيترسم تحت الحقل وبيكبّر
                                    // الشريط دايماً. عدّادنا فوق الحقل وقرب السقف بس.
                                    buildCounter: _noCounter,
                                    textAlign: TextAlign.start,
                                    textDirection: dir,
                                    // مفتاح الإدخال بيبعت (`chat.enter_sends`): الكيبورد
                                    // بيطلع «إرسال» بدل «سطر جديد»، والضغط عليه بيبعت.
                                    textInputAction: enterSends
                                        ? TextInputAction.done
                                        : TextInputAction.newline,
                                    onSubmitted:
                                        enterSends ? (_) => onSend() : null,
                                    style: TextStyle(
                                      fontSize: ChatTypography
                                          .messageSize, // design-lint: ok
                                      height: ChatTypography.messageHeight,
                                      color: c.incomingText,
                                    ),
                                    decoration: InputDecoration(
                                      // فوق تكبير 1.6 الـhint مش بيدخل في الحقل فبيتقص
                                      // لـ«اكت» — نشيله خالص ونسيب الحقل فاضي، أنضف
                                      // من كلمة مقطوعة.
                                      hintText: MediaQuery.textScalerOf(context)
                                                  .scale(1) >
                                              Layout.textScaleCompactThreshold
                                          ? null
                                          : 'رسالة',
                                      hintMaxLines: 1,
                                      hintStyle: TextStyle(
                                        fontSize: ChatTypography.messageSize +
                                            1, // design-lint: ok
                                        height: ChatTypography.messageHeight,
                                        color: c.secondaryText,
                                      ),
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      isDense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        vertical: Space.u13,
                                      ),
                                    ),
                                  );
                                },
                              );
                              final int length = value.text.length;
                              if (length < kMaxMessageChars * 9 ~/ 10) {
                                return field;
                              }
                              // عدّاد الحروف: بيظهر في آخر ١٠٪ من السقف بس،
                              // عشان ما يبقاش سطر دايم في الشريط.
                              final bool over = length > kMaxMessageChars;
                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  field,
                                  Padding(
                                    padding: const EdgeInsetsDirectional.only(
                                      top: Space.u2,
                                      start: Space.u4,
                                      end: Space.u4,
                                    ),
                                    // liveRegion: قارئ الشاشة بيقول السبب لما
                                    // النص يعدّي السقف. من غيرها السبب كان في
                                    // التوست بس، والتوست مش جزء من شجرة
                                    // الـaccessibility ولا بيتقرا تلقائيًا.
                                    child: Semantics(
                                      liveRegion: true,
                                      container: true,
                                      child: Text(
                                        // نص قصير: السطر ده عرضه محدود بعرض
                                        // الحقل، والجملة الطويلة كانت بتتقص من
                                        // أولها («الرسالة» مش ظاهرة).
                                        over
                                            ? 'الحد ${Ar.number(kMaxMessageChars)} حرف'
                                            : '${Ar.number(length)} / ${Ar.number(kMaxMessageChars)}',
                                        textAlign: TextAlign.end,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize:
                                              11, // design-lint: ok (عدّاد صغير جوه المكوّن)
                                          height: 1.2,
                                          color: over
                                              ? context.colors.danger
                                              : c.secondaryText,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      // الزرار ما بيتقفلش أبدًا: الرفع الجاري ما بيمنعش فتح
                      // شرائح المرفقات. القفل القديم كان بيخلي الضغطة تعرض
                      // التولتيب وبس (والرفع اللي بيموت كان بيسيبه مقفول
                      // للأبد).
                      _icon(
                        context,
                        c,
                        Icons.attach_file_rounded,
                        'مرفقات',
                        onOpenAttachments,
                      ),
                      // نفس السبب: الكاميرا بتفتح دايمًا، والحارس على الرفع
                      // نفسه (بيقول للمستخدم لو فيه رفع شغال).
                      //
                      // الكاميرا دايمًا ظاهرة، على أي عرض. كانت بتختفي تحت
                      // ٣٦٠dp بحجة إنها بتاكل عرض الحقل، واللي على شاشة ٣٢٠ كان
                      // بيدوّر عليها ومش لاقيها في الكومبوزر خالص. العرض اللي
                      // اتوفّر وقتها بقى أقل من إنه يستاهل غياب زرار أساسي.
                      _iconWidget(
                        context,
                        c,
                        CameraGlyph(
                          size: _composerGlyph,
                          color: c.inputIcon,
                        ),
                        'كاميرا',
                        onOpenCamera,
                      ),
                      // زر واحد ثابت: مايك للحقل الفاضي وسهم إرسال بعد الكتابة.
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 0),
            // نفس مساحة اللمس بتفضل ثابتة، وVoiceRecordHost بيمنع تسجيل الصوت
            // لما السهم ظاهر.
            _composerAction(context, voice),
          ],
        ),
      ),
    );
  }

  /// Material بيرسم عدّاد الحروف تحت الحقل، وده بيكبّر شريط الكتابة دايماً.
  /// عندنا العدّاد فوق الحقل وجوّاه، وبيظهر قرب السقف بس.
  static Widget? _noCounter(
    BuildContext context, {
    required int currentLength,
    required bool isFocused,
    required int? maxLength,
  }) =>
      null;

  Widget _icon(
    BuildContext context,
    AppChatColors c,
    IconData icon,
    String tooltip,
    VoidCallback? onTap,
  ) {
    return _iconWidget(
      context,
      c,
      Icon(
        icon,
        size: _scaled(context, _composerGlyph, maxFactor: 1.2),
        color: c.inputIcon,
      ),
      tooltip,
      onTap,
    );
  }

  /// نفس [_icon] بس بأي ودجت جوه — الكاميرا أيقونة مرسومة ([CameraGlyph])
  /// مش أيقونة Material، ومحتاجة نفس مساحة اللمس والتباعد بالحرف.
  Widget _iconWidget(
    BuildContext context,
    AppChatColors c,
    Widget icon,
    String tooltip,
    VoidCallback? onTap,
  ) {
    // منطقة اللمس ٤٤ حتى لو الأيقونة نفسها ٢٠: الشكل بيصغر، اللمس لأ.
    // ٤٨×٣ جوه الكبسولة كانت بتسيب للحقل ~٦٦px على ٣٢٠ والتلميح بيتقص
    // لـ«...ة».
    // مقاس ثابت، مش متدرّج مع حجم الخط: التكبير خلّى ٤٤ تبقى ٤٨.٤ على
    // textScale 1.3، والحقل على ٣٢٠ نزل لـ٦٢px.
    const double side = _composerButton;
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(width: side, height: side),
      icon: icon,
    );
  }

  /// زر واحد ثابت: مايك والحقل فاضي، وسهم إرسال بعد أول حرف.
  /// مساحة اللمس ونوع الزر ما بيتغيّروش في إيماءة واحدة.
  Widget _composerAction(
    BuildContext context,
    VoiceRecordController? voice,
  ) {
    final AppChatColors c = AppChatColors.of(context);
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (BuildContext context, TextEditingValue value, Widget? _) {
        final bool hasText = value.text.trim().isNotEmpty;
        final bool pending = !hasText && startingRecording;
        final bool blocked =
            voice != null || sendingText || sendingVoice || pending;
        final VoidCallback? onPressed = hasText
            ? onSend
            : blocked
                ? null
                : onStartRecording;
        return VoiceMicAnchor(
          child: ChatCircleAction(
            key: const ValueKey<String>('composer-action'),
            size: _composerButton,
            onPressed: onPressed,
            background: hasText || !voiceUnsupported
                ? c.sendBtnBg
                : context.colors.card,
            border: !hasText && voiceUnsupported
                ? BorderSide(
                    color: context.colors.border,
                    width: Sizes.borderWidth,
                  )
                : null,
            // مفيش وهج ذهبي تحت زرار أخضر: الظل بيتـرسم **برّا**
            // الدايرة، فلما `accentGold` بقى ذهبي فعلاً (كان مربوط
            // بالأكسنت) بان قوس بني تحتها. القص مش حل لأن الظل
            // أصلاً خارج الحدود — الحل إننا مانحطّهوش.
            shadow: context.shadows.none,
            semanticLabel: hasText ? 'إرسال' : 'تسجيل صوتي',
            child: hasText
                ? Icon(
                    Icons.send_rounded,
                    textDirection: TextDirection.ltr,
                    key: const ValueKey<String>('send'),
                    size: _scaled(context, 22, maxFactor: 1.2),
                    color: c.sendBtnIcon,
                  )
                : pending
                    ? SizedBox(
                        key: const ValueKey<String>('mic-pending'),
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: Sizes.spinnerStroke,
                          color: c.sendBtnIcon,
                        ),
                      )
                    : Icon(
                        Icons.mic_rounded,
                        key: const ValueKey<String>('mic'),
                        size: _scaled(context, 22, maxFactor: 1.2),
                        color: voiceUnsupported
                            ? context.colors.textDisabled
                            : c.sendBtnIcon,
                      ),
          ),
        );
      },
    );
  }

  /// شريط التسجيل في وضع الماكينة السبع حالات.
  ///
  /// التوزيع: حذف (سلة) — كبسولة فيها النقطة الحمرا والعدّاد والموجة
  /// المتمدّدة — إرسال. الكبسولة بتشيل الحد الرفيع بالكامل، والفصل بيحصل
  /// بفرق السطح (inputFieldBg على inputBarBg) زي باقي الفقاعات.
  ///
  /// الموجة بتاخد `Expanded` فبتملا كل المساحة الفاضلة، والنقطة والعدّاد
  /// على اليمين في العربي — مفيش تلت كبسولة فاضي في أي حالة.
  Widget _voiceBar(BuildContext context, VoiceRecordController voice) {
    final c = AppChatColors.of(context);
    final VoiceRecordState state = voice.state;
    final bool paused = state == VoiceRecordState.paused;
    final bool recording =
        state == VoiceRecordState.holding || state == VoiceRecordState.locked;
    final bool canPause = FeatureFlags.voiceLockAndPause &&
        (state == VoiceRecordState.locked || paused);
    // سقف المدة: الشريط بيقول للمستخدم إيه اللي حصل، ويسيبه يختار.
    final bool atLimit = state == VoiceRecordState.limitReached;
    final bool showWave = FeatureFlags.liveEcgWaveform &&
        !atLimit &&
        state != VoiceRecordState.finalizing &&
        state != VoiceRecordState.canceled;
    final bool finalizing = state == VoiceRecordState.finalizing;
    final Color danger = context.colors.danger;
    final double button = _scaled(context, Sizes.sendButton, maxFactor: 1.2);

    // الكبسولة الحمرا (فريم ١١٢ في واتساب): خلفية حمرا خفيفة، نقطة وعدّاد
    // أحمر، إيقاف = مربع أبيض جوه دايرة حمرا، وجنبه دايرة Pause.
    //
    // الحذف مش زرار ظاهر زي واتساب: السحب لبرّه بيلغي التسجيل
    // (VoiceRecordController.onPointerMove)، فمفيش سلة بتاخد مكان.
    final Widget dot = Icon(
      Icons.fiber_manual_record,
      size: 10, // design-lint: ok (نقطة التسجيل جوه الكبسولة)
      color: paused || !recording ? context.colors.textSecondary : danger,
    );

    Widget circleButton({
      required Color background,
      required Widget child,
      required String label,
      VoidCallback? onTap,
    }) {
      return Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          child: Material(
            color: background,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: button,
                height: button,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(
        Space.u8,
        Space.u6,
        Space.u8,
        Space.u8,
      ),
      child: SafeArea(
        top: false,
        // المسافة السفلية مقصودة: الشريط بيقعد على حافة الشاشة، ومن غيرها
        // بيتلزق في شريط النظام على الأجهزة اللي ليها gesture bar.
        bottom: true,
        child: Container(
          constraints: BoxConstraints(minHeight: button),
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u10,
            Space.u4,
            Space.u6,
            Space.u4,
          ),
          decoration: BoxDecoration(
            color: danger.withValues(alpha: Opacities.a12),
            borderRadius: BorderRadius.circular(Radii.pill),
          ),
          child: Row(
            children: <Widget>[
              if (recording) PulseDot(child: dot) else dot,
              const SizedBox(width: Space.u6),
              ValueListenableBuilder<Duration>(
                valueListenable: voice.elapsed,
                builder: (BuildContext context, Duration elapsed, _) {
                  return Text(
                    // أرقام عربية-هندية زي باقي الشاشة، والاتجاه ltr عشان
                    // «١٢:٤٥» ما يتقلبش في سياق عربي.
                    Ar.counter(elapsed),
                    textDirection: TextDirection.ltr,
                    maxLines: 1,
                    style: context.typography.button.copyWith(
                      color: danger,
                      // أرقام بعرض ثابت: العداد بيتغيّر كل ثانية، ومن غير
                      // tabularFigures الكبسولة بتترعش مع كل رقم.
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(width: Space.u10),
              Expanded(
                child: atLimit
                    ? Text(
                        'وصلت للحد الأقصى (١٥ دقيقة) — ابعت أو الغِ',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.meta
                            .copyWith(color: context.colors.textSecondary),
                      )
                    : showWave
                        ? SizedBox(
                            height: 24, // design-lint: ok (داخل كبسولة 48)
                            child: LiveEcgWaveform(
                              samples: voice.waveform.liveSamples,
                              color: danger,
                              mutedColor: context.colors.textSecondary,
                            ),
                          )
                        : const SizedBox.shrink(),
              ),
              if (state == VoiceRecordState.holding) ...<Widget>[
                const SizedBox(width: Space.u4),
                // إشارة سريعة إن فيه سحب لأعلى بيثبّت التسجيل: من غيرها
                // الإيماءة مخفية تمامًا.
                Tooltip(
                  message: 'اسحب لأعلى للقفل',
                  child: Icon(
                    Icons.lock_outline,
                    size: 18, // design-lint: ok (أيقونة تلميح صغيرة)
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
              if (canPause) ...<Widget>[
                const SizedBox(width: Space.u6),
                circleButton(
                  background: context.colors.card,
                  label: paused ? 'استكمال التسجيل' : 'إيقاف مؤقت',
                  onTap: () => unawaited(voice.togglePauseResume()),
                  child: Icon(
                    paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    size: 22, // design-lint: ok (نفس مقاس أيقونة الشريط)
                    color: context.colors.textPrimary,
                  ),
                ),
              ],
              const SizedBox(width: Space.u6),
              // الإيقاف في واتساب هو نفسه «إرسال»: مربع أبيض جوه دايرة
              // حمرا. الشكل الجديد بياخد نفس الأفعال القديمة بالظبط.
              circleButton(
                background: danger,
                label: 'إرسال التسجيل',
                onTap:
                    finalizing ? null : () => unawaited(voice.sendRecording()),
                child: finalizing
                    ? SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth:
                              2, // design-lint: ok (مؤشر صغير جوه الزر)
                          color: context.colors.onMedia,
                        ),
                      )
                    : Container(
                        width: 14, // design-lint: ok (مربع الإيقاف جوه دايرة)
                        height: 14, // design-lint: ok
                        decoration: BoxDecoration(
                          color: context.colors.onMedia,
                          borderRadius: BorderRadius.circular(Radii.r2),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// شريط الانتظار: الإذن لسه معلّق أو `getUserMedia` لسه ما ردّتش.
  ///
  /// مش شريط تسجيل: مفيش نقطة حمرا، مفيش عدّاد، ومفيش زرار إرسال — لأن
  /// مفيش صوت بيتسجل لسه. المستخدم شايف إن الطلب شغال وإنه يقدر يلغي.
  Widget _pendingBar(BuildContext context) {
    final c = AppChatColors.of(context);
    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(
        Space.u8,
        Space.u6,
        Space.u8,
        Space.u8,
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'إلغاء',
              onPressed: onCancelRecording,
              icon: const Icon(Icons.close_rounded),
              color: context.colors.textSecondary,
            ),
            Expanded(
              child: Container(
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(context.radii.lg),
                ),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      height: 14,
                      width: 14,
                      child: CircularProgressIndicator(
                        strokeWidth:
                            2, // design-lint: ok (مؤشر صغير جوه الشريط)
                        color: context.colors.textSecondary,
                      ),
                    ),
                    SizedBox(width: context.spacing.sm),
                    Expanded(
                      child: Text(
                        'بنسأل على إذن الميك…',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.typography.button.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// شريط التسجيل: إلغاء، مؤشر بينور، المدة، السقف، وزرار الإرسال.
  Widget _recordingBar(BuildContext context) {
    final c = AppChatColors.of(context);
    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(
        Space.u8,
        Space.u6,
        Space.u8,
        Space.u8,
      ),
      child: SafeArea(
        top: false,
        child: Stack(
          children: <Widget>[
            Row(
              children: <Widget>[
                IconButton(
                  tooltip: 'احذف التسجيل',
                  onPressed: onCancelRecording,
                  icon: const Icon(Icons.delete_outline),
                  color: context.colors.danger,
                ),
                Expanded(
                  child: Container(
                    height: 44,
                    padding:
                        EdgeInsets.symmetric(horizontal: context.spacing.lg),
                    decoration: BoxDecoration(
                      color: c.inputFieldBg,
                      borderRadius: BorderRadius.circular(context.radii.lg),
                    ),
                    child: Row(
                      children: <Widget>[
                        // النقطة بتنوّر وتطفي طول التسجيل (صف ١٨).
                        PulseDot(
                          child: Icon(
                            Icons.fiber_manual_record,
                            size:
                                12, // design-lint: ok (نقل حرفي لنقطة التسجيل من الشات)
                            color: context.colors.danger,
                          ),
                        ),
                        SizedBox(width: context.spacing.sm),
                        Builder(
                          builder: (BuildContext context) {
                            final TextStyle style =
                                context.typography.button.copyWith(
                              color: context.colors.textPrimary,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            );
                            final ValueListenable<int>? live = recordingSeconds;
                            final String Function(int seconds)? format =
                                recordingLabelBuilder;
                            if (live == null || format == null) {
                              return Text(recordingLabel, style: style);
                            }
                            return ValueListenableBuilder<int>(
                              valueListenable: live,
                              builder: (BuildContext context, int seconds,
                                      Widget? _) =>
                                  Text(format(seconds), style: style),
                            );
                          },
                        ),
                        const Spacer(),
                        // النص من نفس السقف اللي المؤقّت بيستخدمه، مش رقم
                        // مكتوب بالإيد بيتنسى لما السقف يتغيّر.
                        Text(recordingLimitLabel,
                            style: context.typography.meta),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: Space.u8),
                ChatCircleAction(
                  onPressed: sendingVoice ? null : onFinishRecording,
                  semanticLabel: 'إرسال التسجيل',
                  child: sendingVoice
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth:
                                2, // design-lint: ok (مؤشر صغير جوه الزر)
                            color: context.colors.onAccentGold,
                          ),
                        )
                      : Icon(
                          Icons.send_rounded,
                          size: _scaled(context, 22, maxFactor: 1.2),
                          // نفس سبب الأيقونة فوق: السهم مايتقلبش تحت RTL.
                          textDirection: TextDirection.ltr,
                          color: c.sendBtnIcon,
                        ),
                ),
              ],
            ),
            // شعاع التسجيل: بيقول «بسجّل دلوقتي» مش «فاضل كام».
            // بيرسم على الجزء اللي عدّى بس، والصمّام بيوقفه.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<int>(
                valueListenable:
                    recordingSeconds ?? const AlwaysStoppedAnimation<int>(0),
                builder: (BuildContext context, int s, Widget? _) {
                  final int cap = VoiceService.maxRecording.inSeconds;
                  return LaserProgressBar(
                    value: cap == 0 ? 0 : s / cap,
                    color: context.colors.danger,
                    height: 2,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// نفس `_scaled` في شاشة المحادثة: التكبير بياخد سقف عشان الزرار ما يبقاش
/// عملاق مع خط النظام الكبير.
double _scaled(BuildContext context, double value, {double maxFactor = 2}) =>
    MediaQuery.textScalerOf(context)
        .scale(value)
        .clamp(value, value * maxFactor);

/// أول حرف «قوي» في النص هو اللي بيحدد اتجاه الحقل — نفس اللي واتساب
/// بيعمله. الأرقام والإيموجي وعلامات الترقيم محايدة في خوارزمية الـbidi،
/// فمش بتحدد اتجاه؛ حقل فاضي أو كله محايد بيرجع لاتجاه الواجهة.
final RegExp _firstStrongChar = RegExp(
  // RTL: عبري، عربي، سرياني، والصور التقديمية بتاعتهم.
  '[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]'
  // LTR: لاتيني (بالإضافات) ويوناني وكيريلي.
  '|[A-Za-z\u00C0-\u024F\u0370-\u04FF]',
);

TextDirection _typedDirection(String text, TextDirection fallback) {
  final Match? first = _firstStrongChar.firstMatch(text);
  if (first == null) return fallback;
  final int rune = first[0]!.runes.first;
  final bool rtl = (rune >= 0x0590 && rune <= 0x08FF) ||
      (rune >= 0xFB1D && rune <= 0xFDFF) ||
      (rune >= 0xFE70 && rune <= 0xFEFF);
  return rtl ? TextDirection.rtl : TextDirection.ltr;
}
