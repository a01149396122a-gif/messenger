import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/flags/feature_flags.dart';
import '../../core/settings/app_settings_store.dart';
import '../../theme/tokens.dart';
import '../../widgets/design/design.dart';
import 'voice/voice_composer_widgets.dart';
import 'voice/voice_record_controller.dart';

/// شريط الكتابة: حقل كبسولة فيه الإيموجي يمين والمرفقات شمال، وزر دائري
/// واحد برّه على الشمال (مايك لما الحقل فاضي، إرسال أول ما يكتب حرف)،
/// وشريط التسجيل لما المستخدم يسجّل، والشريط بيحترم مساحة الأمان تحت.
///
/// ودجت عرض بس: الكونترولر والفوكس والأفعال كلها جاية من الشات كمعاملات.
/// التنسيق (مين يظهر: قارئ / تسجيل / كتابة) هنا، والقرارات في الشات.
/// مفتاح الإدخال بيبعت؟ الويب ببيبعت بـEnter دايمًا (`webDefault`)،
/// والموبايل بيتبع `chat.enter_sends` من [AppSettingsStore].
bool enterSendsEnabled({required bool webDefault}) =>
    webDefault || AppSettingsStore.instance.enterSends.value;

class ChatComposerBar extends StatelessWidget {
  const ChatComposerBar({
    super.key,
    required this.canWrite,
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
    required this.recordingLimitLabel,
    required this.onKeyEvent,
    required this.onChanged,
    required this.onSend,
    required this.onStartRecording,
    required this.onCancelRecording,
    required this.onFinishRecording,
    required this.onOpenStickers,
    required this.onOpenAttachments,
    this.voice,
  });

  /// المستخدم قارئ في الجروب: مفيش كتابة خالص.
  final bool canWrite;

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
    // المستمع الثابت: نوعه ومفتاحه ما بيتغيّرش مهما اتغيّر اللي تحته.
    return VoiceRecordHost(controller: voice, child: bar);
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
            'انت قارئ في المجموعة دي — تقدر تقرأ بس.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: c.secondaryText), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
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
        horizontal: Space.u16 + sideInset,
        vertical: Space.u8,
      ),
      child: SafeArea(
        top: false,
        // كبسولة واحدة: المايك/الإرسال في دايرة 44 على اليمين، الحقل في
        // النص، والمرفقات والإيموجي على الشمال.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            Expanded(
              child: Container(
                constraints: BoxConstraints(
                  minHeight: _scaled(context, Sizes.sendButton, maxFactor: 1.2),
                ),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(Radii.r24),
                  border: Border.all(
                    color: focused
                        ? context.p.accent
                        : c.inputFieldBorder,
                    width: focused ? Sizes.focusBorderWidth : Sizes.borderWidth,
                  ),
                ),
                padding: const EdgeInsets.all(Space.u4),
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
                        child: TextField(
                          controller: controller,
                          focusNode: focusNode,
                          onChanged: onChanged,
                          minLines: 1,
                          // المواصفة: الحقل بيطول لحد u140 وبعدها بيتزحلق
                          // جوّه بدل ما الكومبوزر ياكل الشاشة.
                          // 6 أسطر ≈ u140 (نص 17 / ارتفاع 1.37): بعدها
                          // بيتزحلق جوّه الحقل بدل ما الكومبوزر ياكل الشاشة.
                          maxLines: 6,
                          textAlign: TextAlign.right,
                          // مفتاح الإدخال بيبعت (`chat.enter_sends`): الكيبورد
                          // بيطلع «إرسال» بدل «سطر جديد»، والضغط عليه بيبعت.
                          textInputAction: enterSends
                              ? TextInputAction.done
                              : TextInputAction.newline,
                          onSubmitted: enterSends ? (_) => onSend() : null,
                          style: TextStyle(
                            fontSize: ChatTypography.messageSize, // design-lint: ok
                            height: ChatTypography.messageHeight,
                            color: c.incomingText,
                          ),
                          decoration: InputDecoration(
                            // فوق تكبير 1.6 الـhint مش بيدخل في الحقل فبيتقص
                            // لـ«اكت» — نشيله خالص ونسيب الحقل فاضي، أنضف
                            // من كلمة مقطوعة.
                            hintText: MediaQuery.textScalerOf(context).scale(1) >
                                    Layout.textScaleCompactThreshold
                                ? null
                                : 'اكتب رسالة…',
                            hintMaxLines: 1,
                            hintStyle: TextStyle(
                              fontSize: ChatTypography.messageSize + 1, // design-lint: ok
                              height: ChatTypography.messageHeight,
                              color: c.secondaryText,
                            ),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            isDense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: Space.u13),
                          ),
                        ),
                      ),
                    ),
                    _icon(
                      context,
                      c,
                      Icons.attach_file_rounded,
                      'مرفقات',
                      sendingMedia ? null : onOpenAttachments,
                    ),
                    _icon(
                      context,
                      c,
                      Icons.photo_camera_outlined,
                      'كاميرا',
                      sendingMedia ? null : onOpenAttachments,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: Space.u8),
            // المايك/الإرسال بره الكبسولة على الشمال، زي المرجع.
            _action(context, c, voice),
          ],
        ),
      ),
    );
  }

  Widget _icon(
    BuildContext context,
    AppChatColors c,
    IconData icon,
    String tooltip,
    VoidCallback? onTap,
  ) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      padding: EdgeInsets.zero,
      constraints: BoxConstraints.tightFor(
        width: _scaled(context, 34, maxFactor: 1.2)
            .clamp(context.sizes.touchTargetMin, double.infinity),
        height: _scaled(context, 46, maxFactor: 1.2)
            .clamp(context.sizes.touchTargetMin, double.infinity),
      ),
      icon: Icon(
        icon,
        size: _scaled(context, 22, maxFactor: 1.2),
        color: c.inputIcon,
      ),
    );
  }

  /// الزر الدائري الواحد: مايك والحقل فاضي، ويتحول سهم إرسال في 150ms أول
  /// ما يكتب حرف.
  Widget _action(
    BuildContext context,
    AppChatColors c,
    VoiceRecordController? voice,
  ) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasText = value.text.trim().isNotEmpty;
        // أثناء الإرسال الزرار بيفضل «إرسال» معطّل، مش مايك: النص بيتفضى
        // فورًا عشان الرسالة تظهر، ولو رجع مايك في اللحظة دي أي ضغطة
        // تانية بتسجّل صوت بدل ما تبعت.
        final sending = sendingText;
        // طلب الميك معلّق: الزر بيفضل مقفول وبيعرض سبينر بدل المايك.
        final pending = startingRecording;
        // المايك المعطّل (جهاز مش بيدعم التسجيل): الزر بيبان معطّل بخلفية
        // card وحد border وأيقونة textDisabled — أوضح وأمين على التباين
        // من تخفيف الذهبي.
        final voiceDisabled = !hasText && !sending && voiceUnsupported;
        // المواصفة: زر دائري واحد touchTargetMin (48).
        final double actionSize =
            _scaled(context, Sizes.touchTargetMin, maxFactor: 1.2);
        return SizedBox(
          width: actionSize,
          height: actionSize,
          // المواصفة: توهج ذهبي على زر الإرسال/المايك بس.
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // الزر المعطّل من غير توهج: التوهج معناه «فعّال».
              boxShadow: voiceDisabled
                  ? context.shadows.none
                  : context.shadows.goldGlow,
            ),
            // رد اللمس الموحّد: نفس نبضة الإرسال والمايك (impact) زي
            // باقي الأزرار الكبيرة في التطبيق.
            child: Pressable(
              haptic: PressHaptic.impact,
              // الزرار دايرة، فالمسار الغامق (DecoratedBox) بيطلع نفس
              // البكسلات بالظبط — ومن غير كده Pressable بتاخد مسار
              // ColorFiltered اللي بيسيب saveLayer شغال طول عمر الزرار،
              // على أكتر عنصر بيتلمس في التطبيق.
              borderRadius: BorderRadius.circular(actionSize / 2),
              enabled: hasText || (!sending && !sendingVoice && !pending),
              child: Material(
                color: voiceDisabled
                    ? context.colors.card
                    : (sending
                        ? context.p.accent
                            .withValues(alpha: Opacities.a60)
                        : context.p.accent),
                shape: CircleBorder(
                  side: voiceDisabled
                      ? BorderSide(
                          color: context.colors.border,
                          width: Sizes.borderWidth,
                        )
                      : BorderSide.none,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: hasText
                      ? onSend
                      : (voice != null || sending || sendingVoice || pending
                          ? null
                          : onStartRecording),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: context.motion.fast,
                      switchInCurve: context.motion.popCurve,
                      switchOutCurve: context.motion.exitCurve,
                      // المواصفة: الأيقونة بتكبر من 0.70 لـ1 وهي بتبدّل (صف ٢٠).
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: 0.70, end: 1).animate(anim),
                          child: child,
                        ),
                      ),
                      child: hasText || sending
                          ? Icon(
                              Icons.send_rounded,
                              textDirection: TextDirection.rtl,
                              semanticLabel: 'إرسال',
                              key: const ValueKey<String>('send'),
                              size: _scaled(context, 22, maxFactor: 1.2),
                              color: context.colors.onAccentGold,
                            )
                          : pending
                              ? SizedBox(
                                  key: const ValueKey<String>('mic-pending'),
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2, // design-lint: ok (مؤشر صغير جوه الزر)
                                    color: context.colors.onAccentGold,
                                  ),
                                )
                              : Icon(
                                  Icons.mic_rounded,
                                  semanticLabel: 'تسجيل صوتي',
                                  key: const ValueKey<String>('mic'),
                                  size: _scaled(context, 24, maxFactor: 1.2),
                                  // مش مدعوم: الزرار بيفضل ظاهر بلون باهت، والضغط
                                  // بيشرح السبب — بدل ما يبان شغال وهو ميّت.
                                  // المايك المعطّل: textDisabled المعتم (قرار
                                  // التصميم) بدل تخفيف الذهبي بشفافية 0.45.
                                  color: voiceUnsupported
                                      ? context.colors.textDisabled
                                      : context.colors.onAccentGold,
                                ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }


  /// شريط التسجيل في وضع الماكينة السبع حالات.
  ///
  /// نفس شكل [_recordingBar] (نفس المقاسات ونفس الألوان) لكن المحتوى بيتغذى
  /// من حالة الماكينة: موجة حية بدل النقطة الثابتة، وزرار إيقاف/استكمال
  /// للمسجل المثبّت. كل الأرقام هنا منقولة من [_recordingBar] بنفس الوسوم —
  /// مفيش رقم جديد مخترع.
  Widget _voiceBar(BuildContext context, VoiceRecordController voice) {
    final c = AppChatColors.of(context);
    final VoiceRecordState state = voice.state;
    final bool canPause = FeatureFlags.voiceLockAndPause &&
        (state == VoiceRecordState.locked || state == VoiceRecordState.paused);
    final bool showWave = FeatureFlags.liveEcgWaveform &&
        (state == VoiceRecordState.holding ||
            state == VoiceRecordState.locked);
    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(Space.u8, Space.u6, Space.u8, Space.u8),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'إلغاء',
              onPressed: () => unawaited(voice.cancelRecording()),
              icon: const Icon(Icons.close_rounded),
              color: context.colors.danger,
            ),
            Expanded(
              child: Container(
                height: 44, // design-lint: ok (نفس ارتفاع كبسولة شريط التسجيل)
                padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(context.radii.lg),
                  border: Border.all(
                    color: context.colors.danger
                        .withValues(alpha: Opacities.a35),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    if (showWave)
                      Expanded(
                        child: SizedBox(
                          height: 28, // design-lint: ok (داخل كبسولة 44)
                          // الموجة من باليتة الشات نفسها، مش باليتة تانية
                          // جوه نفس الشاشة: السيان كان بيدخل لون غريب على
                          // شاشة كلها أخضر.
                          child: LiveEcgWaveform(
                            samples: voice.waveform.liveSamples,
                            color: c.statusRead,
                            mutedColor: c.secondaryText
                                .withValues(alpha: Opacities.a35),
                          ),
                        ),
                      )
                    else
                      PulseDot(
                        child: Icon(
                          Icons.fiber_manual_record,
                          size: 12, // design-lint: ok (نقل حرفي لنقطة التسجيل)
                          color: context.colors.danger,
                        ),
                      ),
                    SizedBox(width: context.spacing.sm),
                    ValueListenableBuilder<Duration>(
                      valueListenable: voice.elapsed,
                      builder: (BuildContext context, Duration elapsed, _) {
                        return Text(
                          _voiceDurationLabel(elapsed, state),
                          style: context.typography.button.copyWith(
                            color: context.colors.textPrimary,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        );
                      },
                    ),
                    const Spacer(),
                    if (canPause)
                      IconButton(
                        tooltip: state == VoiceRecordState.paused
                            ? 'استكمال'
                            : 'إيقاف مؤقت',
                        onPressed: () => unawaited(voice.togglePauseResume()),
                        icon: Icon(
                          state == VoiceRecordState.paused
                              ? Icons.play_arrow_rounded
                              : Icons.pause_rounded,
                          size: 22, // design-lint: ok (نفس مقاس أيقونة الشريط)
                        ),
                        color: context.colors.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
            SizedBox(width: context.spacing.sm),
            SizedBox(
              height: 48, // design-lint: ok (نفس زر الإرسال في الشريط)
              width: 48, // design-lint: ok
              child: ElevatedButton(
                onPressed: state == VoiceRecordState.finalizing
                    ? null
                    : () => unawaited(voice.sendRecording()),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  minimumSize: const Size(48, 48), // design-lint: ok
                ),
                child: const Icon(
                  Icons.send_rounded,
                  size: 22, // design-lint: ok (نقل حرفي لأيقونة الإرسال)
                  textDirection: TextDirection.rtl,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// المدة زي ما الشات بيعرضها: د:ث، ومن غير وميض.
  String _voiceDurationLabel(Duration elapsed, VoiceRecordState state) {
    final int seconds = elapsed.inSeconds;
    final String mm = (seconds ~/ 60).toString();
    final String ss = (seconds % 60).toString().padLeft(2, '0');
    return 'بنسجل $mm:$ss';
  }

  /// شريط الانتظار: الإذن لسه معلّق أو `getUserMedia` لسه ما ردّتش.
  ///
  /// مش شريط تسجيل: مفيش نقطة حمرا، مفيش عدّاد، ومفيش زرار إرسال — لأن
  /// مفيش صوت بيتسجل لسه. المستخدم شايف إن الطلب شغال وإنه يقدر يلغي.
  Widget _pendingBar(BuildContext context) {
    final c = AppChatColors.of(context);
    return Container(
      color: c.inputBarBg,
      padding: const EdgeInsets.fromLTRB(Space.u8, Space.u6, Space.u8, Space.u8),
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
                  border: Border.all(color: c.inputFieldBorder),
                ),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      height: 14,
                      width: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2, // design-lint: ok (مؤشر صغير جوه الشريط)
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
      padding: const EdgeInsets.fromLTRB(Space.u8, Space.u6, Space.u8, Space.u8),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            IconButton(
              tooltip: 'إلغاء',
              onPressed: onCancelRecording,
              icon: const Icon(Icons.close_rounded),
              color: context.colors.danger,
            ),
            Expanded(
              child: Container(
                height: 44,
                padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
                decoration: BoxDecoration(
                  color: c.inputFieldBg,
                  borderRadius: BorderRadius.circular(context.radii.lg),
                  border: Border.all(
                    color: context.colors.danger
                        .withValues(alpha: Opacities.a35),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    // النقطة بتنوّر وتطفي طول التسجيل (صف ١٨).
                    PulseDot(
                      child: Icon(
                        Icons.fiber_manual_record,
                        size: 12, // design-lint: ok (نقل حرفي لنقطة التسجيل من الشات)
                        color: context.colors.danger,
                      ),
                    ),
                    SizedBox(width: context.spacing.sm),
                    Text(
                      recordingLabel,
                      // أرقام بعرض ثابت: العداد بيتغيّر كل ثانية، ومن غير
                      // tabularFigures السطر كله بيرجّع ويتقدّم مع كل رقم.
                      style: context.typography.button.copyWith(
                        color: context.colors.textPrimary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // النص من نفس السقف اللي المؤقّت بيستخدمه، مش رقم
                    // مكتوب بالإيد بيتنسى لما السقف يتغيّر.
                    Text(
                      recordingLimitLabel,
                      style: context.typography.meta,
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(width: context.spacing.sm),
            SizedBox(
              height: 48,
              width: 48,
              child: ElevatedButton(
                onPressed: sendingVoice ? null : onFinishRecording,
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: const CircleBorder(),
                  minimumSize: const Size(48, 48),
                ),
                child: sendingVoice
                    ? SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2, // design-lint: ok (نقل حرفي لمؤشر الإرسال من الشات)
                          color: context.colors.surface,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        size: 22, // design-lint: ok (نقل حرفي لأيقونة الإرسال من الشات)
                        textDirection: TextDirection.rtl,
                      ),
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
