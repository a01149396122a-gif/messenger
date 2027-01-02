import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../design/app_motion.dart';

import '../../config/features.dart';
import '../../config/oauth.dart';
import '../../data/auth_service.dart';
import '../../design/app_design.dart';
import '../../design/widgets/google_g_icon.dart';
import '../../data/app_version.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import 'forgot_password_sheet.dart';
import '../settings/settings_widgets.dart';
import '../../theme/tokens.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth, this.notice});

  final AuthService auth;

  /// رسالة بتظهر فوق الشاشة أول ما تفتح — بتستخدم لما الجلسة تخلص لوحدها
  /// أو المستخدم يطلع من حسابه، عشان يعرف ليه رجع لشاشة الدخول.
  final String? notice;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  /// مفتاح الفورم بيتجدد مع تبديل الدخول/التسجيل: حالات الخطأ القديمة كانت
  /// بتفضل معلّقة تحت الحقول، فتظهر تحت الحقل الغلط بعد التبديل.
  GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _displayName = TextEditingController();
  final _username = TextEditingController();

  bool _busy = false;
  bool _googleBusy = false;

  /// التحقق التلقائي بيتفتح بعد أول محاولة إرسال بس: قبل كده الفورم ساكت،
  /// وبعد كده الخطأ بيختفي أول ما الحقل يبقى صالح بدل ما يفضل معلّق تحته.
  bool _autovalidate = false;
  bool _isSignUp = false;
  bool _showPassword = false;
  String? _error;
  String? _info;

  /// مفتاح شريط الخطأ: بنسكرول له لما رسالة جديدة تظهر، عشان المستخدم
  /// اللي واقف عند الزرار تحت يشوف الرسالة بدل ما تطلع فوق الشاشة.
  final GlobalKey _errorKey = GlobalKey();
  String? _revealedError;

  final ScrollController _scroll = ScrollController();

  /// رقم البناء: المختبرين بيتأكدوا بيه إنهم على النسخة الجديدة قبل الدخول.
  String? _version;
  bool _needsConfirm = false;

  @override
  void initState() {
    super.initState();
    _info = widget.notice;
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final label = await AppVersion.label();
    if (mounted && label != null) setState(() => _version = label);
  }

  @override
  void dispose() {
    // مسح القيم الحساسة قبل ما الـcontrollers تتشال: أي عقدة بتفضل في
    // شجرة الـsemantics (أو في كاش المتصفح) ما تبقاش شايلة إيميل/باسورد.
    _email.clear();
    _password.clear();
    _confirm.clear();
    _scroll.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _displayName.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    if (_googleBusy) return;
    setState(() {
      _googleBusy = true;
      _error = null;
      _info = null;
    });
    try {
      final res = await widget.auth.signInWithGoogle();
      if (res == null) {
        // المستخدم قفل نافذة جوجل — مفيش خطأ نعرضه
        return;
      }
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.googleError(e));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _submit() async {
    // من أول محاولة إرسال، التحقق بيمشي مع الكتابة: الرسالة الحمرا بتختفي
    // بمجرد ما الحقل يبقى صالح.
    if (!_autovalidate) setState(() => _autovalidate = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
      _needsConfirm = false;
    });

    try {
      if (_isSignUp) {
        // قبل التسجيل: نتأكد إن الاسم متاح، وإلا auth بيرجّع خطأ غامض.
        // `null` = الفحص نفسه فشل → بنكمّل، والسيرفر هو الحكم.
        final free = await widget.auth.usernameAvailable(_username.text);
        if (free == false) {
          if (mounted) {
            setState(() {
              _error = 'الاسم ده محجوز، اختار غيره.';
              _busy = false;
            });
          }
          return;
        }
        final res = await widget.auth.signUp(
          _email.text.trim(),
          _password.text,
          _displayName.text.isEmpty ? 'مستخدم' : _displayName.text,
          _username.text,
        );
        // إيميل متسجل قبل كده: Supabase (مع تأكيد الإيميل) بيرجّع مستخدم
        // من غير هويات ومن غير أي خطأ — يعني «نجح» والحساب مش جديد.
        // من غير الفحص ده المستخدم بيفتكر إنه عمل حساب وهو لسه على
        // الحساب القديم، ويفضل يدور على رسالة تأكيد مش هتيجي.
        final identities = res.user?.identities;
        if (identities != null && identities.isEmpty) {
          if (mounted) {
            setState(() {
              _error =
                  'الإيميل ده متسجل قبل كده. ادخل بيه، أو استرجع كلمة السر لو نسيتها.';
              _isSignUp = false;
              _busy = false;
            });
          }
          return;
        }
        if (res.session == null && mounted) {
          setState(() {
            _info =
                'اتعمل الحساب. لو الإيميل محتاج تأكيد، افتح اللينك اللي اتبعتلك وبعدين ادخل.';
            _isSignUp = false;
          });
        }
      } else {
        await widget.auth.signIn(_email.text.trim(), _password.text);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AuthService.arabicError(e);
          // الإيميل مش متأكد؟ بنوري المستخدم طريق يبعت التأكيد تاني بدل
          // ما يفضل واقف عند رسالة مفيش بعدها حاجة يعملها.
          _needsConfirm = e is AuthException &&
              e.message.toLowerCase().contains('email not confirmed');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// بيشيل رسالة الخطأ (وزرار «ابعت التأكيد تاني») أول ما المستخدم يعدّل
  /// أي حقل — الرسالة بتتكلم عن محاولة قديمة، مش عن اللي بيكتبه دلوقتي.
  void _clearErrorOnEdit() {
    if (_error == null && !_needsConfirm) return;
    if (!mounted) return;
    setState(() {
      _error = null;
      _needsConfirm = false;
    });
  }

  /// إعادة إرسال لينك تأكيد الإيميل.
  Future<void> _resendConfirm() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'اكتب الإيميل اللي سجلت بيه');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.auth.resendConfirmation(email);
      if (!mounted) return;
      setState(() {
        _info =
            'بعتنا لينك تأكيد جديد على $email. لو مش لاقيه، بص في مجلد الرسايل غير المرغوبة.';
        _needsConfirm = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  ///
  /// على الويب: نفس عنوان الصفحة (لازم يكون مسجّل في Redirect URLs).
  /// على الموبايل: عنوان نسخة الويب، لأن اللينك بيفتح المتصفح — التطبيق
  /// مفيهوش deep link، فمفيش طريقة اللينك يرجع للتطبيق نفسه.
  Future<void> _sendResetLink() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'اكتب الإيميل اللي سجلت بيه');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final redirect = kIsWeb
          ? Uri.base.replace(query: '', fragment: '').toString()
          : kWebAppUrl;
      await widget.auth.sendPasswordResetLink(email, redirectTo: redirect);
      if (!mounted) return;
      // مفيش وعد كاذب: الطلب بيرجع OK حتى لما إرسال الإيميل نفسه يفشل
      // (SMTP)، فـ«بعتنا لينك» كانت بتظهر والإيميل عمره ما وصل.
      setState(() => _info = kIsWeb
          ? 'لو الإيميل ده مسجل، هيوصلك لينك لتعيين كلمة سر جديدة.'
          : 'لو الإيميل ده مسجل، هيوصلك لينك على بريدك — افتحه في المتصفح '
              '(بيفتح نسخة الويب)، حدد كلمة سر جديدة، وبعدها ادخل بيها هنا.');
    } catch (e) {
      // نفس مابر مسار الاسترجاع: «مشكلة إرسال الإيميل» ليها رسالة
      // مفهومة، وإيميل مش مسجل مايقولش إنه مش مسجل.
      if (mounted) setState(() => _error = AuthService.recoveryError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// قواعد الاستخدام: اللي التطبيق بيعمله ببياناتك، والحاجات اللي
  /// ممنوعة. مختصرة وحقيقية — مفيش كلام قانوني مش متأكدين منه.
  void _showRules() {
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      scrollBody: false,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsetsDirectional.fromSTEB(
            sheetContext.spacing.xl,
            0,
            sheetContext.spacing.xl,
            sheetContext.spacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('قواعد الاستخدام', style: sheetContext.texts.titleMedium),
              SizedBox(height: sheetContext.spacing.md),
              for (final line in const <String>[
                'اسمك واسم المستخدم وصورة بروفايلك بيظهروا للناس اللي بتكلمهم.',
                'رسايلك بتتخزن على سيرفر التطبيق عشان توصل للطرف التاني وأجهزتك.',
                'رقم موبايلك مش مطلوب. لو ربطته، بيتحوّل لبصمة على جهازك — '
                    'الرقم نفسه مش بيتبعت ولا بيتخزن في أي مكان.',
                'ممنوع الإزعاج أو الرسايل الجماعية. الحظر والإبلاغ موجودين في '
                    'كل محادثة.',
                'تقدر تحذف حسابك في أي وقت من الإعدادات، وبيمسح بياناتك.',
              ])
                Padding(
                  padding: EdgeInsetsDirectional.only(
                      bottom: sheetContext.spacing.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text('•  ', style: sheetContext.texts.bodyMedium),
                      Expanded(
                        child: Text(line,
                            style: sheetContext.texts.bodyMedium
                                ?.copyWith(height: 1.5)),
                      ),
                    ],
                  ),
                ),
              SizedBox(height: sheetContext.spacing.md),
              SizedBox(
                width: double.infinity,
                child: AppFilledButton(
                  onPressed: () => Navigator.of(sheetContext).pop(),
                  child: const Text('تمام'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // الـpromotion مابيشتغلش على حقل جوه closure، فبنمسك القيمة محليًا.
    final version = _version;
    // الشاشات القصيرة (٣٦٠×٦٤٠ مثلًا): العمود أطول من الشاشة، فبنقلّل
    // المسافات واللوجو عشان الزرار الأساسي ورقم النسخة يبانوا.
    final bool compact = MediaQuery.sizeOf(context).height < 700;
    // رسالة خطأ جديدة = نسكرول لها مرة واحدة عشان تبان، حتى لو المستخدم
    // كان واقف عند الزرار تحت الشاشة.
    if (_error != null && _error != _revealedError) {
      _revealedError = _error;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final errorContext = _errorKey.currentContext;
        if (errorContext != null && errorContext.mounted) {
          Scrollable.ensureVisible(
            errorContext,
            alignment:
                0.1, // design-lint: ok (نسبة محاذاة سكرول، مش قيمة بصرية)
            duration: context.motion.normal,
            curve: context.motion.standardCurve,
          );
        }
      });
    }
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Flexible(
                  child: Stack(
                    children: <Widget>[
                      Scrollbar(
                        controller: _scroll,
                        // على الشاشة القصيرة الشريط بيفضل ظاهر: من غيره
                        // المستخدم بيفتكر الشاشة ناقصة.
                        thumbVisibility: compact,
                        child: SingleChildScrollView(
                          controller: _scroll,
                          padding: EdgeInsetsDirectional.fromSTEB(
                            compact ? Space.u16 : Space.u24,
                            compact ? Space.u16 : Space.u24,
                            compact ? Space.u16 : Space.u24,
                            compact ? Space.u8 : Space.u12,
                          ),
                          child: Form(
                key: _formKey,
                autovalidateMode: _autovalidate
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // الشعار 64 داخل حاوية card بحد ذهبي وr20، والأيقونة 32.
                    Center(
                      child: Container(
                        width: compact ? Space.u40 : Space.u64,
                        height: compact ? Space.u40 : Space.u64,
                        decoration: BoxDecoration(
                          color: context.colors.card,
                          borderRadius: BorderRadius.circular(Radii.r20),
                          border: Border.all(
                            color: context.colors.accentGoldBorder,
                            width: Sizes.borderWidth,
                          ),
                        ),
                        child: AppLogo(
                          size: Sizes.iconXxl,
                          color: context.colors.accentGold,
                        ),
                      ),
                    ),
                    SizedBox(height: compact ? Space.u12 : Space.u16),
                    Text(
                      appBranding.appName,
                      textAlign: TextAlign.center,
                      style: context.typography.displayTitle.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                    // الشاشات القصيرة: السطر التعريفي ده تزيين مش محتوى،
                    // ومساحته بتفرق في وصول الزرار الأساسي من غير تمرير.
                    // (سطر الموافقة على القواعد نص قانوني وبيفضل ظاهر دايمًا.)
                    if (!compact) ...[
                      const SizedBox(height: Space.u8),
                      Text(
                        appBranding.tagline,
                        textAlign: TextAlign.center,
                        style: context.typography.subtitle.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ],
                    SizedBox(height: compact ? Space.u16 : Space.u24),
                    OutlinedButton.icon(
                      onPressed: _googleBusy || _busy ? null : _google,
                      icon: _googleBusy
                          ? SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: context.colors.primary,
                              ),
                            )
                          : const GoogleGIcon(size: 22),
                      label: Text(
                        googleSignInConfigured
                            ? 'الدخول بجوجل'
                            : 'الدخول بجوجل (هيتظبط قريب)',
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          Sizes.touchTargetMin,
                        ),
                        foregroundColor: context.colors.primary,
                        side: BorderSide(color: context.colors.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(context.radii.md),
                        ),
                      ),
                    ),
                    SizedBox(height: compact ? Space.u12 : Space.u20),
                    Row(
                      children: [
                        Expanded(child: Divider(color: context.colors.border)),
                        Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: context.spacing.md),
                          child: Text('أو بالإيميل',
                              style: context.texts.bodySmall),
                        ),
                        Expanded(child: Divider(color: context.colors.border)),
                      ],
                    ),
                    SizedBox(height: compact ? Space.u12 : Space.u24),

                    // كارت النموذج: card + r16 + حد ذهبي + ظل card.
                    Container(
                      padding: const EdgeInsets.all(Space.u16),
                      decoration: BoxDecoration(
                        color: context.colors.card,
                        borderRadius: BorderRadius.circular(Radii.r16),
                        border: Border.all(
                          color: context.colors.accentGoldBorder,
                          width: Sizes.borderWidth,
                        ),
                        boxShadow: context.shadows.card,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          // شريط التاب: حاوية واحدة surface بـr12، والتاب النشط
                          // لوحده اللي عليه حد ذهبي.
                          Container(
                            padding: const EdgeInsets.all(Space.u4),
                            decoration: BoxDecoration(
                              color: context.colors.surface,
                              borderRadius: BorderRadius.circular(Radii.r12),
                            ),
                            child: Row(
                              children: <Widget>[
                                for (final signUp in <bool>[false, true])
                                  Expanded(
                                    child: Padding(
                                      padding: EdgeInsetsDirectional.only(
                                        start: signUp ? Space.u4 : 0,
                                        end: signUp ? 0 : Space.u4,
                                      ),
                                      // قارئ الشاشة: التابات كانت InkWell عريانة،
                                      // فمش معلنة كأزرار ولا بتقول المختار منها إيه.
                                      child: Semantics(
                                        button: true,
                                        selected: _isSignUp == signUp,
                                        label: signUp ? 'إنشاء حساب' : 'تسجيل الدخول',
                                        child: InkWell(
                                        borderRadius:
                                            BorderRadius.circular(Radii.r12),
                                        onTap: _busy || _isSignUp == signUp
                                            ? null
                                            : () => setState(() {
                                                  _isSignUp = signUp;
                                                  _error = null;
                                                  _info = null;
                                                  _needsConfirm = false;
                                                  _formKey =
                                                      GlobalKey<FormState>();
                                                }),
                                        child: Container(
                                          height: Sizes.touchTargetMin,
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: _isSignUp == signUp
                                                ? context
                                                    .colors.accentGoldSubtle
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(
                                                Radii.r12),
                                            border: Border.all(
                                              color: _isSignUp == signUp
                                                  ? context
                                                      .colors.accentGoldBorder
                                                  : Colors.transparent,
                                              width: Sizes.borderWidth,
                                            ),
                                          ),
                                          child: Text(
                                            signUp ? 'إنشاء حساب' : 'دخول',
                                            style: context.typography.button
                                                .copyWith(
                                              color: _isSignUp == signUp
                                                  ? context.colors.accentGold
                                                  : context
                                                      .colors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      )),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: Space.u16),

                          if (_isSignUp) ...[
                            AppTextField(
                              controller: _displayName,
                              textInputAction: TextInputAction.next,
                              style: context.typography.body,
                              labelText: 'اسمك',
                              hintText: 'الاسم اللي هيشوفوه',
                              validator: (v) {
                                if (v == null || v.trim().isEmpty)
                                  return 'اكتب اسمك';
                                if (v.trim().length > 40)
                                  return 'الاسم طويل أوي';
                                return null;
                              },
                            ),
                            const SizedBox(height: Space.u12),
                            AppTextField(
                              controller: _username,
                              // اسم المستخدم لاتيني بحروف إنجليزي.
                              isLatin: true,
                              textInputAction: TextInputAction.next,
                              style: context.typography.body,
                              labelText: 'اسم المستخدم',
                              hintText: 'abdullah_99',
                              prefixText: '@',
                              helperText:
                                  'من ٣ لـ ٢٠ حرف: حروف إنجليزي صغيرة وأرقام و _ بس',
                              validator: (v) {
                                final value = (v ?? '').trim().toLowerCase();
                                if (value.isEmpty) return 'اختار اسم مستخدم';
                                if (value.length < 3 || value.length > 20)
                                  return 'اسم المستخدم من ٣ لـ ٢٠ حرف';
                                if (!RegExp(r'^[a-z0-9_]+$').hasMatch(value)) {
                                  return 'حروف إنجليزي صغيرة وأرقام و _ بس';
                                }
                                return null;
                              },
                            ),
                            const SizedBox(height: Space.u12),
                          ],

                          AppTextField(
                            controller: _email,
                            // إيميل لاتيني: المؤشر والـhint في نفس الناحية.
                            isLatin: true,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            // ملء تلقائي من المتصفح/النظام، ومن غير تصحيح تلقائي
                            // أو مسافات: المسافة جوه الإيميل كانت بتخليه «مش
                            // صحيح» من غير ما المستخدم يشوفها.
                            autofillHints: const <String>[AutofillHints.email],
                            autocorrect: false,
                            enableSuggestions: false,
                            inputFormatters: <TextInputFormatter>[
                              FilteringTextInputFormatter.deny(RegExp(r'\s')),
                            ],
                            style: context.typography.body,
                            // الخطأ اللي ظهر من محاولة فاشلة بيتشال أول ما
                            // المستخدم يعدّل: الرسالة الحمرا وهي واقفة على حقل
                            // اتصلّح بتخلّي المستخدم يفتكر إنه لسه غلط.
                            onChanged: (_) => _clearErrorOnEdit(),
                            labelText: 'الإيميل',
                            hintText: 'you@example.com',
                            validator: (v) {
                              final value = (v ?? '').trim();
                              if (value.isEmpty) return 'اكتب الإيميل';
                              if (!value.contains('@') || !value.contains('.'))
                                return 'الإيميل مش صحيح';
                              return null;
                            },
                          ),
                          const SizedBox(height: Space.u12),

                          AppTextField(
                            controller: _password,
                            // باسورد لاتيني: المؤشر والـhint في نفس الناحية.
                            isLatin: true,
                            obscureText: !_showPassword,
                            autofillHints: <String>[
                              _isSignUp
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            textInputAction: TextInputAction.done,
                            style: context.typography.body,
                            labelText: 'كلمة السر',
                            hintText: '٨ حروف على الأقل',
                            // زر العين 48×48 أيقونة 20.
                            suffixIcon: SizedBox(
                              width: Sizes.touchTargetMin,
                              height: Sizes.touchTargetMin,
                              child: IconButton(
                                tooltip: _showPassword
                                    ? 'إخفاء كلمة السر'
                                    : 'إظهار كلمة السر',
                                icon: Icon(
                                  _showPassword
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: Sizes.iconMd,
                                  color: context.colors.textSecondary,
                                ),
                                onPressed: () => setState(
                                    () => _showPassword = !_showPassword),
                              ),
                            ),
                            onFieldSubmitted: (_) => _busy ? null : _submit(),
                            // تعديل كلمة السر لازم يعيد تقييم حقل التأكيد:
                            // الخطأ «الكلمتين مش زي بعض» كان بيفضل ظاهر بعد
                            // ما المستخدم يصلّح الحقل الأول، لأن الفاليديشن
                            // بيشتغل على الحقل اللي اتغيّر بس.
                            onChanged: (_) {
                              _clearErrorOnEdit();
                              if (_autovalidate) {
                                _formKey.currentState?.validate();
                              }
                            },
                            validator: (v) {
                              if ((v ?? '').isEmpty) return 'اكتب كلمة السر';
                              // الطول بيتحقق منه في التسجيل بس. في الدخول
                              // الحساب موجود بالفعل وسياسة السيرفر هي
                              // المرجع، والقيد هنا كان بيمنع الطلب من
                              // الوصول للسيرفر أصلاً لحساب بكلمة سر أقدم
                              // من ٦ حروف.
                              if (_isSignUp && (v ?? '').length < kMinPasswordLength) {
                                return 'كلمة السر قصيرة، خليها '
                                    '$kMinPasswordLength حروف على الأقل';
                              }
                              return null;
                            },
                          ),

                          if (_isSignUp) ...[
                            const SizedBox(height: Space.u12),
                            AppTextField(
                              controller: _confirm,
                              isLatin: true,
                              obscureText: !_showPassword,
                              textInputAction: TextInputAction.done,
                              style: context.typography.body,
                              labelText: 'أكد كلمة السر',
                              validator: (v) {
                                if ((v ?? '').isEmpty) return 'أكد كلمة السر';
                                if (v != _password.text) {
                                  return 'الكلمتين مش زي بعض';
                                }
                                return null;
                              },
                            ),
                          ],
                          // استرجاع كلمة السر مكانه تحت حقل الباسورد مباشرة — ده
                          // اللي بيدوّر عليه اللي نسيها، مش تحت زرار الدخول.
                          if (!_isSignUp &&
                              (passwordResetWithCode || passwordResetWithLink))
                            Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: TextButton(
                                onPressed: _busy
                                    ? null
                                    : (passwordResetWithCode
                                        ? () => showAppSheet<void>(
                                              context: context,
                                              isScrollControlled: true,
                                              // الشيت خطوتين (إيميل ← كود وكلمة سر
                                              // جديدة)، فبيتسكرول جوّاه عشان آخر
                                              // خطوة ما تتقطعش مع تكبير الخط.
                                              scrollBody: true,
                                              backgroundColor:
                                                  context.colors.card,
                                              // نفس عرض عمود النموذج (٤٦٠) بدل
                                              // ٥٦٠: اللوحة كانت بتطلع أوسع من
                                              // النموذج اللي تحتها.
                                              constraints: const BoxConstraints(
                                                maxWidth: Layout.maxWidthForm,
                                                maxHeight: double.infinity,
                                              ),
                                              builder: (_) =>
                                                  ForgotPasswordSheet(
                                                auth: widget.auth,
                                                initialEmail: _email.text,
                                              ),
                                            )
                                        : _sendResetLink),
                                child: const Text('نسيت كلمة السر؟'),
                              ),
                            ),

                          if (_error != null) ...[
                            const SizedBox(height: Space.u16),
                            KeyedSubtree(
                              key: _errorKey,
                              child: settingsErrorBar(context, _error!),
                            ),
                          ],
                          if (_info != null) ...[
                            const SizedBox(height: Space.u16),
                            Text(
                              _info!,
                              style: context.texts.labelMedium?.copyWith(
                                color: context.colors.primary,
                                height: 1.5,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],

                          if (_needsConfirm) ...[
                            TextButton(
                              onPressed: _busy ? null : _resendConfirm,
                              child: const Text('ابعت لينك التأكيد تاني'),
                            ),
                          ],
                          if (_isSignUp) ...[
                            const SizedBox(height: Space.u16),
                            Center(
                              child: Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: <Widget>[
                                  Text('بإنشائك حساب، أنت موافق على',
                                      style: context.texts.bodySmall),
                                  TextButton(
                                    onPressed: _showRules,
                                    child: const Text('قواعد الاستخدام'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: Space.u4),
                    const SizedBox(height: Space.u8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _isSignUp = !_isSignUp;
                                _error = null;
                                _info = null;
                                _needsConfirm = false;
                                // فورم جديد = مفيش رسايل خطأ معلّقة من
                                // الشاشة التانية، والقيم المكتوبة بتفضل.
                                _formKey = GlobalKey<FormState>();
                                // والفورم الجديد بيرجع ساكت لحد أول إرسال.
                                _autovalidate = false;
                              }),
                      child: Text(_isSignUp
                          ? 'عندي حساب بالفعل — دخول'
                          : 'معنديش حساب — أعمل واحد'),
                    ),
                    const SizedBox(height: Space.u8),
                    Text(
                      'الدخول بالإيميل بس، ومش مطلوب رقم موبايل.',
                      textAlign: TextAlign.center,
                      style: context.texts.bodySmall,
                    ),
                    // رقم البناء: المختبر بيتأكد إنه على النسخة الجديدة قبل
                    // ما يسجّل دخول، بدل ما يدوّر في الإعدادات.
                    if (version != null) ...[
                      SizedBox(height: context.spacing.xs),
                      // الجزء اللاتيني في مقطع LTR لوحده: من غيره الـbidi
                      // بيقلب «0.3.57+77» في سياق عربي.
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            'نسخة',
                            style: context.typography.caption.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                          SizedBox(width: Space.u4),
                          // الرقم في مقطع LTR لوحده عشان الـbidi ميعكسوش.
                          Text(
                            version,
                            textDirection: TextDirection.ltr,
                            style: context.typography.caption.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ],
                      ],
                    ),
                  ),
                ),
                ),
                      // تدرّج خفيف في آخر منطقة التمرير: المحتوى بيفادى قبل
                      // الزرار بدل ما يتقطع فجأة، وبيبان إن تحته حاجة
                      // بتتمرّر.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: IgnorePointer(
                          child: Container(
                            height: Space.u24,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: <Color>[
                                  context.colors.surface.withValues(alpha: 0),
                                  context.colors.surface,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // الزرار الأساسي ثابت تحت منطقة التمرير: باين على طول ومش
                // بيتحرك مع المحتوى (زي واتساب).
                Container(
                  padding: EdgeInsetsDirectional.only(
                    start: compact ? Space.u16 : Space.u24,
                    end: compact ? Space.u16 : Space.u24,
                    top: Space.u8,
                    bottom: compact ? Space.u8 : Space.u12,
                  ),
                  child: settingsPrimaryButton(
                    context,
                    label: _isSignUp ? 'إنشاء حساب' : 'دخول',
                    loading: _busy,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
