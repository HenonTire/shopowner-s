import 'package:flutter/material.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/pages/onboarding/verify_email_notice_page.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/pages/login.dart';

class SignupFlowPage extends StatefulWidget {
  const SignupFlowPage({super.key, this.register});

  final Future<AuthUser> Function(RegisterRequest request)? register;

  @override
  State<SignupFlowPage> createState() => _SignupFlowPageState();
}

class _SignupFlowPageState extends State<SignupFlowPage> {
  static const int _totalSteps = 3;

  final PageController _pageController = PageController();
  final GlobalKey<FormState> _basicFormKey = GlobalKey<FormState>();
  final GlobalKey<FormState> _passwordFormKey = GlobalKey<FormState>();
  final FocusNode _nameFocus = FocusNode();
  final FocusNode _emailFocus = FocusNode();
  final FocusNode _phoneFocus = FocusNode();
  final FocusNode _passwordFocus = FocusNode();

  final TextEditingController _nameCtrl = TextEditingController();

  final TextEditingController _emailCtrl = TextEditingController();
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _passwordCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();

  int _currentStep = 0;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _submitError;
  Map<String, String> _fieldErrors = <String, String>{};

  @override
  void initState() {
    super.initState();
    _nameCtrl.addListener(() => _clearFieldError('name'));
    _emailCtrl.addListener(() => _clearFieldError('email'));
    _phoneCtrl.addListener(() => _clearFieldError('phone_number'));
    _passwordCtrl.addListener(() => _clearFieldError('password'));
    _passwordCtrl.addListener(_rebuild);
    _confirmCtrl.addListener(_rebuild);
  }

  void _rebuild() => setState(() {});

  void _clearFieldError(String key) {
    final List<String> keys = key == 'name'
        ? <String>['name', 'first_name', 'last_name']
        : key == 'phone_number'
        ? <String>['phone_number', 'phone']
        : <String>[key];
    if (keys.any(_fieldErrors.containsKey) || _submitError != null) {
      setState(() {
        _fieldErrors = Map<String, String>.of(_fieldErrors)
          ..removeWhere((String field, String value) => keys.contains(field));
        _submitError = null;
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _phoneFocus.dispose();
    _passwordFocus.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  // ── Password strength ────────────────────────────────────────────────────

  int get _passwordStrength {
    final String p = _passwordCtrl.text;
    if (p.isEmpty) return 0;
    int score = 0;
    if (p.length >= 8) score++;
    if (p.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) score++;
    if (RegExp(r'[0-9]').hasMatch(p)) score++;
    if (RegExp(r'[!@#\$%^&*(),.?":{}|<>]').hasMatch(p)) score++;
    return score.clamp(0, 4);
  }

  String get _passwordStrengthLabel {
    switch (_passwordStrength) {
      case 0:
      case 1:
        return 'Weak';
      case 2:
        return 'Fair';
      case 3:
        return 'Good';
      default:
        return 'Strong';
    }
  }

  Color get _passwordStrengthColor {
    switch (_passwordStrength) {
      case 0:
      case 1:
        return const Color(0xFFC62828);
      case 2:
        return const Color(0xFFE09B18);
      case 3:
        return const Color(0xFF2E7D32);
      default:
        return const Color(0xFF1B8F4D);
    }
  }

  bool get _passwordsMatch =>
      _confirmCtrl.text.isNotEmpty && _passwordCtrl.text == _confirmCtrl.text;

  // ── Navigation ───────────────────────────────────────────────────────────

  void _goToStep(int step) {
    setState(() => _currentStep = step);
    _pageController.animateToPage(
      step,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _next() {
    if (_currentStep == 0 &&
        !(_basicFormKey.currentState?.validate() ?? false)) {
      return;
    }
    if (_currentStep == 1) {
      if (!(_passwordFormKey.currentState?.validate() ?? false)) return;
      if (!_passwordsMatch) return;
    }
    if (_currentStep < _totalSteps - 1) {
      _goToStep(_currentStep + 1);
    } else {
      _submit();
    }
  }

  void _back() {
    if (_currentStep > 0) {
      _goToStep(_currentStep - 1);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _submitError = null;
      _fieldErrors = <String, String>{};
    });
    try {
      final String fullName = _nameCtrl.text.trim();
      final List<String> parts = fullName.split(RegExp(r'\s+'));
      final String firstName = parts.first;
      final String lastName = parts.length > 1
          ? parts.sublist(1).join(' ')
          : '';

      final RegisterRequest req = RegisterRequest(
        firstName: firstName,
        lastName: lastName,
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        phoneNumber: _phoneCtrl.text.trim().isEmpty
            ? null
            : _phoneCtrl.text.trim(),
      );
      final AuthUser createdUser = await (widget.register ??
          BackendAuthService().register)(req);

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => VerifyEmailNoticePage(
            email: createdUser.email,
            password: _passwordCtrl.text,
          ),
        ),
      );
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        _submitError = safeUserMessage(error);
        _fieldErrors = error.fieldErrors;
      });
      _focusFirstInvalidField();
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitError = 'Registration failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _focusFirstInvalidField() async {
    FocusNode? focus;
    int targetStep = 0;
    for (final String key in _fieldErrors.keys) {
      if (key == 'name' || key == 'first_name' || key == 'last_name') {
        focus = _nameFocus;
        break;
      }
      if (key == 'email') {
        focus = _emailFocus;
        break;
      }
      if (key == 'phone' || key == 'phone_number') {
        focus = _phoneFocus;
        break;
      }
      if (key == 'password') {
        focus = _passwordFocus;
        targetStep = 1;
        break;
      }
    }
    if (focus == null) return;
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    if (_currentStep != targetStep) {
      setState(() => _currentStep = targetStep);
      await _pageController.animateToPage(
        targetStep,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      if (!mounted) return;
    }
    focus.requestFocus();
    final BuildContext? fieldContext = focus.context;
    if (fieldContext != null && fieldContext.mounted) {
      await Scrollable.ensureVisible(fieldContext);
    }
  }

  bool get _hasDuplicateEmail =>
      (_fieldErrors['email'] ?? '').toLowerCase().contains('already exists');

  Future<void> _useDifferentEmail() async {
    await _goToStepForField('email');
    _emailFocus.requestFocus();
    _emailCtrl.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _emailCtrl.text.length,
    );
  }

  Future<void> _goToStepForField(String field) async {
    final int target = field == 'password' ? 1 : 0;
    if (_currentStep != target) {
      await _pageController.animateToPage(
        target,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
      if (mounted) setState(() => _currentStep = target);
    }
  }

  void _openLogin() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LoginPage(initialIdentifier: _emailCtrl.text.trim()),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgTop = isDark
        ? const Color(0xFF172026)
        : const Color(0xFFEAF5EE);
    final Color bgBottom = scheme.surface;

    final InputDecorationTheme inputTheme = InputDecorationTheme(
      filled: true,
      fillColor: scheme.onPrimary.withValues(alpha: 0.04),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      labelStyle: AppThemes.poppins(
        context,
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface.withValues(alpha: 0.60),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.onSurface.withValues(alpha: 0.14)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.onSurface.withValues(alpha: 0.14)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFC62828)),
      ),
    );

    return Scaffold(
      backgroundColor: bgBottom,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[bgTop, bgBottom, bgBottom],
            stops: const <double>[0.0, 0.24, 1.0],
          ),
        ),
        child: SafeArea(
          child: Theme(
            data: Theme.of(context).copyWith(inputDecorationTheme: inputTheme),
            child: Column(
              children: <Widget>[
                _buildHeader(context, scheme),
                Expanded(
                  child: PageView(
                    controller: _pageController,
                    physics: const NeverScrollableScrollPhysics(),
                    children: <Widget>[
                      _buildBasicInfoStep(context, scheme),
                      _buildPasswordStep(context, scheme),
                      _buildReviewStep(context, scheme),
                    ],
                  ),
                ),
                _buildBottomActions(context, scheme),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Header with animated progress ───────────────────────────────────────

  Widget _buildHeader(BuildContext context, ColorScheme scheme) {
    const List<String> stepLabels = <String>['Your info', 'Password', 'Review'];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                onPressed: _back,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  'Create your shop owner account',
                  style: AppThemes.poppins(
                    context,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: List<Widget>.generate(_totalSteps, (int i) {
              final bool done = i < _currentStep;
              final bool active = i == _currentStep;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == _totalSteps - 1 ? 0 : 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        height: 5,
                        decoration: BoxDecoration(
                          color: (done || active)
                              ? scheme.primary
                              : scheme.onSurface.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stepLabels[i],
                        style: AppThemes.poppins(
                          context,
                          fontSize: 10,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: active
                              ? scheme.primary
                              : scheme.onSurface.withValues(alpha: 0.45),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  // ── Step 1: Basic info ──────────────────────────────────────────────────

  Widget _buildBasicInfoStep(BuildContext context, ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Form(
        key: _basicFormKey,
        child: _stepCard(
          context,
          icon: Icons.person_outline_rounded,
          title: "Let's start with the basics",
          subtitle: 'This is how customers and Shikela will identify you.',
          children: <Widget>[
            TextFormField(
              controller: _nameCtrl,
              focusNode: _nameFocus,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.badge_outlined),
                errorText:
                    _fieldErrors['name'] ??
                    _fieldErrors['first_name'] ??
                    _fieldErrors['last_name'],
              ),
              validator: (String? v) => (v == null || v.trim().length < 2)
                  ? 'Enter your full name'
                  : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _emailCtrl,
              focusNode: _emailFocus,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Email address',
                prefixIcon: Icon(Icons.alternate_email_rounded),
                errorText: _fieldErrors['email'],
              ),
              validator: (String? v) {
                final String value = v?.trim() ?? '';
                if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value)) {
                  return 'Enter a valid email address';
                }
                return null;
              },
            ),
            if (_hasDuplicateEmail) ...<Widget>[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: <Widget>[
                  TextButton(
                    onPressed: _openLogin,
                    child: const Text('Log in'),
                  ),
                  TextButton(
                    onPressed: _useDifferentEmail,
                    child: const Text('Use a different email'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _phoneCtrl,
              focusNode: _phoneFocus,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Phone number (optional)',
                prefixIcon: Icon(Icons.phone_outlined),
                errorText:
                    _fieldErrors['phone_number'] ?? _fieldErrors['phone'],
              ),
              validator: (String? value) {
                final String phone = value?.trim() ?? '';
                if (phone.isNotEmpty &&
                    !RegExp(r'^\+?[0-9][0-9\s()-]{6,19}$').hasMatch(phone)) {
                  return 'Enter a valid phone number.';
                }
                return null;
              },
            ),
          ],
        ),
      ),
    );
  }

  // ── Step 2: Password ─────────────────────────────────────────────────────

  Widget _buildPasswordStep(BuildContext context, ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: Form(
        key: _passwordFormKey,
        child: _stepCard(
          context,
          icon: Icons.lock_outline_rounded,
          title: 'Secure your account',
          subtitle: 'Choose a password only you know.',
          children: <Widget>[
            TextFormField(
              controller: _passwordCtrl,
              focusNode: _passwordFocus,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: 'Password',
                errorText: _fieldErrors['password'],
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
              validator: (String? v) =>
                  (v == null || v.length < 8) ? 'At least 8 characters' : null,
            ),
            const SizedBox(height: 10),
            if (_passwordCtrl.text.isNotEmpty) ...<Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: _passwordStrength / 4,
                        minHeight: 5,
                        backgroundColor: scheme.onSurface.withValues(
                          alpha: 0.10,
                        ),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _passwordStrengthColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _passwordStrengthLabel,
                    style: AppThemes.poppins(
                      context,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: _passwordStrengthColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            TextFormField(
              controller: _confirmCtrl,
              obscureText: _obscureConfirm,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Confirm password',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
              validator: (String? v) {
                if (v == null || v.isEmpty) return 'Confirm your password';
                if (v != _passwordCtrl.text) return 'Passwords do not match';
                return null;
              },
            ),
            if (_confirmCtrl.text.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Icon(
                    _passwordsMatch
                        ? Icons.check_circle_rounded
                        : Icons.cancel_rounded,
                    size: 15,
                    color: _passwordsMatch
                        ? const Color(0xFF1B8F4D)
                        : const Color(0xFFC62828),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _passwordsMatch
                        ? 'Passwords match'
                        : "Passwords don't match yet",
                    style: AppThemes.poppins(
                      context,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: _passwordsMatch
                          ? const Color(0xFF1B8F4D)
                          : scheme.onSurface.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Step 3: Review ───────────────────────────────────────────────────────

  Widget _buildReviewStep(BuildContext context, ColorScheme scheme) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      child: _stepCard(
        context,
        icon: Icons.fact_check_outlined,
        title: 'Review your details',
        subtitle:
            "Make sure everything's correct before creating your account.",
        children: <Widget>[
          _reviewRow(
            context,
            scheme,
            icon: Icons.badge_outlined,
            label: 'Full name',
            value: _nameCtrl.text.trim(),
            stepToEdit: 0,
          ),
          const Divider(height: 22),
          _reviewRow(
            context,
            scheme,
            icon: Icons.alternate_email_rounded,
            label: 'Email',
            value: _emailCtrl.text.trim(),
            stepToEdit: 0,
          ),
          const Divider(height: 22),
          _reviewRow(
            context,
            scheme,
            icon: Icons.phone_outlined,
            label: 'Phone',
            value: _phoneCtrl.text.trim().isEmpty
                ? 'Not provided'
                : _phoneCtrl.text.trim(),
            stepToEdit: 0,
          ),
          const Divider(height: 22),
          _reviewRow(
            context,
            scheme,
            icon: Icons.lock_outline_rounded,
            label: 'Password',
            value: '•' * _passwordCtrl.text.length,
            stepToEdit: 1,
          ),
          if (_submitError != null) ...<Widget>[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFC62828).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFC62828).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 18,
                    color: Color(0xFFC62828),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _submitError!,
                      style: AppThemes.poppins(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFC62828),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _reviewRow(
    BuildContext context,
    ColorScheme scheme, {
    required IconData icon,
    required String label,
    required String value,
    required int stepToEdit,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: scheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: AppThemes.poppins(
                  context,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: AppThemes.poppins(
                  context,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => _goToStep(stepToEdit),
          child: Text(
            'Edit',
            style: AppThemes.poppins(
              context,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  // ── Shared card wrapper ──────────────────────────────────────────────────

  Widget _stepCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required List<Widget> children,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: scheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: AppThemes.poppins(
                        context,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppThemes.poppins(
                        context,
                        fontSize: 11,
                        color: scheme.onSurface.withValues(alpha: 0.55),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  // ── Bottom actions ───────────────────────────────────────────────────────

  Widget _buildBottomActions(BuildContext context, ColorScheme scheme) {
    final bool isLastStep = _currentStep == _totalSteps - 1;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      decoration: BoxDecoration(
        color: scheme.surface,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: <Widget>[
            if (_currentStep > 0)
              Expanded(
                child: OutlinedButton(
                  onPressed: _isLoading ? null : _back,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Back',
                    style: AppThemes.poppins(
                      context,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            if (_currentStep > 0) const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _next,
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isLoading
                    ? SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : Text(
                        isLastStep ? 'Create account' : 'Continue',
                        style: AppThemes.poppins(
                          context,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: scheme.onPrimary,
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
