import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shop_manager/pages/onboarding/create_shop_page.dart';
import 'package:shop_manager/services/auth_service.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/core/errors/app_exception.dart';

/// Shown right after registration. Registration returns no token, so this
/// page polls in two phases:
///   Phase A — no session yet: repeatedly attempt login() until it succeeds
///             (handles both "not verified yet" and any future backend
///             enforcement that blocks login for unverified accounts).
///   Phase B — session obtained: poll fetchMyProfile() (like
///             VerifyAccountPage) until email_verified is true, then
///             navigate into CreateShopPage automatically.
class VerifyEmailNoticePage extends StatefulWidget {
  const VerifyEmailNoticePage({
    super.key,
    required this.email,
    required this.password,
  });

  final String email;
  final String password;

  @override
  State<VerifyEmailNoticePage> createState() => _VerifyEmailNoticePageState();
}

class _VerifyEmailNoticePageState extends State<VerifyEmailNoticePage> {
  bool _resending = false;
  int _resendSeconds = 60;
  Timer? _cooldownTimer;

  Timer? _pollTimer;
  bool _checking = false;
  bool _hasSession = false;

  bool _manualChecking = false;
  String? _manualError;

  @override
  void initState() {
    super.initState();
    _startCooldown();
    _startPolling();
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(() => _resendSeconds = 60);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (!mounted || _resendSeconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _resendSeconds--);
    });
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (
      Timer timer,
    ) async {
      if (_checking) return; // avoid overlapping calls if one is slow
      _checking = true;
      try {
        if (!_hasSession) {
          // Phase A: try to obtain a session.
          await BackendAuthService().login(
            LoginRequest(identifier: widget.email, password: widget.password),
          );
          if (!mounted) return;
          setState(() => _hasSession = true);
          // Fall through immediately to a profile check on this same tick
          // so we don't wait a full extra interval.
          await _checkProfile();
        } else {
          // Phase B: session exists, check real verification flag.
          await _checkProfile();
        }
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _manualError =
              'Your email is not verified yet. Please check your inbox.';
        });
      } finally {
        _checking = false;
      }
    });
  }

  Future<void> _checkProfile() async {
    final AuthUser user = await BackendAuthService().fetchMyProfile();
    if (!mounted) return;
    if (user.isVerified) {
      _pollTimer?.cancel();
      _goToShopSetup();
    }
  }

  Future<void> _manualCheckAndLogin() async {
    setState(() {
      _manualChecking = true;
      _manualError = null;
    });
    try {
      await BackendAuthService().login(
        LoginRequest(identifier: widget.email, password: widget.password),
      );
      if (!mounted) return;
      final AuthUser user = await BackendAuthService().fetchMyProfile();
      if (!mounted) return;
      if (user.isVerified) {
        _pollTimer?.cancel();
        _goToShopSetup();
      } else {
        setState(
          () => _manualError =
              'Your email isn\'t verified yet. Please check your inbox.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _manualError = safeUserMessage(e));
    } finally {
      if (mounted) setState(() => _manualChecking = false);
    }
  }

  Future<void> _resend() async {
    setState(() => _resending = true);
    try {
      await BackendAuthService().resendVerificationEmail(widget.email);
      if (!mounted) return;
      _startCooldown();
      _showSnack('Verification email sent.');
    } catch (e) {
      if (!mounted) return;
      _showSnack(safeUserMessage(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: AppThemes.poppins(
            context,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _goToShopSetup() {
    // Session is already saved in AuthSessionStore by login()/fetchMyProfile().
    // New shop owners land on CreateShopPage next, which chains into the
    // add-product onboarding flow once a shop is created.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const CreateShopPage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgTop = isDark
        ? const Color(0xFF172026)
        : const Color(0xFFEAF5EE);
    final Color bgBottom = scheme.surface;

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
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Center(
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.mark_email_read_outlined,
                      color: scheme.primary,
                      size: 36,
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Check your inbox',
                  textAlign: TextAlign.center,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'We sent a verification link to\n${widget.email}\n\nOpen it — this screen will move on automatically once it\'s confirmed.',
                  textAlign: TextAlign.center,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface.withValues(alpha: 0.62),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Waiting for verification…',
                      style: AppThemes.poppins(
                        context,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface.withValues(alpha: 0.60),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: _manualChecking ? null : _manualCheckAndLogin,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _manualChecking
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Text(
                          "I've verified — Continue",
                          style: AppThemes.poppins(
                            context,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimary,
                          ),
                        ),
                ),
                if (_manualError != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    _manualError!,
                    textAlign: TextAlign.center,
                    style: AppThemes.poppins(
                      context,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFC62828),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Center(
                  child: _resending
                      ? SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.onSurface.withValues(alpha: 0.4),
                          ),
                        )
                      : (_resendSeconds > 0
                            ? Text(
                                'Resend in ${_resendSeconds}s',
                                style: AppThemes.poppins(
                                  context,
                                  fontSize: 11,
                                  color: scheme.onSurface.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              )
                            : GestureDetector(
                                onTap: _resend,
                                child: Text(
                                  'Resend email',
                                  style: AppThemes.poppins(
                                    context,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.primary,
                                  ),
                                ),
                              )),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
