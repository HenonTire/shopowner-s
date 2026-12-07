import 'package:flutter/material.dart';

import 'package:shop_manager/pages/onboarding/shop_access_gate.dart';
import 'package:shop_manager/pages/onboarding/signup_flow_page.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/core/errors/app_exception.dart';

class LoginPage extends StatefulWidget {
  LoginPage({
    super.key,
    AuthService? authService,
    this.initialIdentifier = '',
    this.initialMessage,
    this.isDarkMode = false,
    this.onThemeChanged,
  }) : authService = authService ?? BackendAuthService();

  final AuthService authService;
  final String initialIdentifier;
  final String? initialMessage;
  final bool isDarkMode;
  final ValueChanged<bool>? onThemeChanged;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  static const Color _errorColor = Color(0xFFC62828);

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final TextEditingController _identifierController = TextEditingController();

  final TextEditingController _passwordController = TextEditingController();

  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _errorMessage;
  String? _identifierError;
  String? _passwordError;

  @override
  void initState() {
    super.initState();
    _identifierController.text = widget.initialIdentifier;
    _errorMessage = widget.initialMessage;
    _identifierController.addListener(() {
      if (_identifierError != null || _errorMessage != null) {
        setState(() {
          _identifierError = null;
          _errorMessage = null;
        });
      }
    });
    _passwordController.addListener(() {
      if (_passwordError != null || _errorMessage != null) {
        setState(() {
          _passwordError = null;
          _errorMessage = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------
  // AUTHENTICATION
  // ---------------------------------------------------------

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final FormState? form = _formKey.currentState;

    if (form == null || !form.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await widget.authService.login(
        LoginRequest(
          identifier: _identifierController.text.trim(),
          password: _passwordController.text,
        ),
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => ShopAccessGate(
            isDarkMode: widget.isDarkMode,
            onThemeChanged: widget.onThemeChanged,
          ),
        ),
      );
    } on AuthFailure catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.message;
        if (error.message.toLowerCase().contains('credential') ||
            error.message.toLowerCase().contains('password')) {
          _passwordError = 'Check your password and try again.';
        }
      });
    } on AppException catch (error) {
      if (!mounted) return;
      setState(() {
        final Duration? wait = error.retryAfter;
        _errorMessage = wait == null || wait.inSeconds <= 0
            ? error.userMessage
            : '${error.userMessage} Try again in ${wait.inSeconds} seconds.';
        _identifierError =
            error.fieldErrors['identifier'] ??
            error.fieldErrors['email'] ??
            error.fieldErrors['phone'];
        _passwordError =
            error.fieldErrors['password'] ?? error.fieldErrors['new_password'];
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'Unable to log in. Please try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  // ---------------------------------------------------------
  // MAIN PAGE
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildBrandHeader(context),

                  const SizedBox(height: 32),

                  _buildWelcomeSection(context),

                  const SizedBox(height: 28),

                  _buildLoginForm(context),

                  const SizedBox(height: 28),

                  _buildSignupFooter(context),

                  const SizedBox(height: 24),

                  _buildBottomNote(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // BRAND HEADER
  // ---------------------------------------------------------

  Widget _buildBrandHeader(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Row(
      children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.storefront_rounded,
            color: scheme.onPrimary,
            size: 25,
          ),
        ),

        const SizedBox(width: 12),

        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Shikela',
              style: AppThemes.poppins(
                context,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: scheme.onSurface,
              ),
            ),

            Text(
              'YOUR BUSINESS, CONNECTED.',
              style: AppThemes.poppins(
                context,
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.48),
                letterSpacing: 1.1,
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------
  // WELCOME SECTION
  // ---------------------------------------------------------

  Widget _buildWelcomeSection(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Welcome back.',
          style: AppThemes.poppins(
            context,
            fontSize: 31,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),

        const SizedBox(height: 10),

        Text(
          'Sign in to continue managing your shop, '
          'products and business.',
          style: AppThemes.poppins(
            context,
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: scheme.onSurface.withValues(alpha: 0.62),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------
  // LOGIN FORM
  // ---------------------------------------------------------

  Widget _buildLoginForm(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // IDENTIFIER

            _buildFieldLabel(context, 'Email or username'),

            const SizedBox(height: 9),

            TextFormField(
              controller: _identifierController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.none,
              autofillHints: const [AutofillHints.username],
              enabled: !_isSubmitting,
              style: AppThemes.poppins(
                context,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              decoration: _buildInputDecoration(
                context,
                hint: 'Enter your email or username',
                icon: Icons.person_outline_rounded,
              ).copyWith(errorText: _identifierError),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter your email or username';
                }

                return null;
              },
            ),

            const SizedBox(height: 24),

            // PASSWORD
            _buildFieldLabel(context, 'Password'),

            const SizedBox(height: 9),

            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              enabled: !_isSubmitting,
              onFieldSubmitted: (_) => _submit(),
              style: AppThemes.poppins(
                context,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
              decoration:
                  _buildInputDecoration(
                    context,
                    hint: 'Enter your password',
                    icon: Icons.lock_outline_rounded,
                  ).copyWith(
                    errorText: _passwordError,
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword
                          ? 'Show password'
                          : 'Hide password',
                      onPressed: _isSubmitting
                          ? null
                          : () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: scheme.onSurface.withValues(alpha: 0.50),
                        size: 21,
                      ),
                    ),
                  ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return 'Please enter your password';
                }

                return null;
              },
            ),

            // ERROR MESSAGE
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              child: _errorMessage == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: _buildErrorBanner(context, _errorMessage!),
                    ),
            ),

            const SizedBox(height: 30),

            // LOGIN BUTTON
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  disabledBackgroundColor: scheme.primary.withValues(
                    alpha: 0.55,
                  ),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: _isSubmitting
                      ? SizedBox(
                          key: const ValueKey('loading'),
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Row(
                          key: const ValueKey('login'),
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Log in',
                              style: AppThemes.poppins(
                                context,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: scheme.onPrimary,
                              ),
                            ),

                            const SizedBox(width: 10),

                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 19,
                              color: scheme.onPrimary,
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // FIELD LABEL
  // ---------------------------------------------------------

  Widget _buildFieldLabel(BuildContext context, String label) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Text(
      label,
      style: AppThemes.poppins(
        context,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface.withValues(alpha: 0.85),
      ),
    );
  }

  // ---------------------------------------------------------
  // INPUT DECORATION
  // ---------------------------------------------------------

  InputDecoration _buildInputDecoration(
    BuildContext context, {
    required String hint,
    required IconData icon,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    OutlineInputBorder border(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return InputDecoration(
      hintText: hint,

      hintStyle: AppThemes.poppins(
        context,
        fontSize: 13,
        fontWeight: FontWeight.w400,
        color: scheme.onSurface.withValues(alpha: 0.38),
      ),

      prefixIcon: Icon(
        icon,
        size: 21,
        color: scheme.onSurface.withValues(alpha: 0.48),
      ),

      filled: true,

      fillColor: scheme.onSurface.withValues(alpha: 0.035),

      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),

      border: border(scheme.onSurface.withValues(alpha: 0.12)),

      enabledBorder: border(scheme.onSurface.withValues(alpha: 0.13)),

      focusedBorder: border(scheme.primary, 1.5),

      errorBorder: border(_errorColor),

      focusedErrorBorder: border(_errorColor, 1.5),

      errorStyle: AppThemes.poppins(
        context,
        fontSize: 11,
        fontWeight: FontWeight.w500,
        color: _errorColor,
      ),
    );
  }

  // ---------------------------------------------------------
  // ERROR BANNER
  // ---------------------------------------------------------

  Widget _buildErrorBanner(BuildContext context, String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: _errorColor.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _errorColor.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: _errorColor, size: 20),

          const SizedBox(width: 10),

          Expanded(
            child: Text(
              message,
              style: AppThemes.poppins(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: _errorColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // SIGNUP FOOTER
  // ---------------------------------------------------------

  Widget _buildSignupFooter(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          "Don't have an account?",
          style: AppThemes.poppins(
            context,
            fontSize: 13,
            fontWeight: FontWeight.w400,
            color: scheme.onSurface.withValues(alpha: 0.60),
          ),
        ),

        TextButton(
          onPressed: _isSubmitting
              ? null
              : () {
                  Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (context) => const SignupFlowPage(),
                    ),
                  );
                },
          style: TextButton.styleFrom(
            foregroundColor: scheme.primary,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: const Size(44, 44),
          ),
          child: Text(
            'Create account',
            style: AppThemes.poppins(
              context,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------
  // BOTTOM NOTE
  // ---------------------------------------------------------

  Widget _buildBottomNote(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(
          Icons.verified_user_outlined,
          size: 14,
          color: scheme.onSurface.withValues(alpha: 0.38),
        ),

        const SizedBox(width: 6),

        Text(
          'Your business journey starts here.',
          style: AppThemes.poppins(
            context,
            fontSize: 11,
            fontWeight: FontWeight.w400,
            color: scheme.onSurface.withValues(alpha: 0.42),
          ),
        ),
      ],
    );
  }
}
