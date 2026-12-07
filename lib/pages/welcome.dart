import 'package:flutter/material.dart';

import 'package:shop_manager/pages/login.dart';
import 'package:shop_manager/pages/onboarding/signup_flow_page.dart';
import 'package:shop_manager/theme/app_themes.dart';

/// Landing / onboarding page shown before authentication.
///
/// Redesigned to communicate that Shikela is a connected business
/// ecosystem (shop owners + suppliers + marketers + couriers + payments),
/// not a generic shopping app. Navigation and public API are unchanged —
/// only the visual presentation was rebuilt.
class WelcomePage extends StatefulWidget {
  const WelcomePage({
    super.key,
    required this.isDarkMode,
    required this.onThemeChanged,
    this.message,
  });

  final bool isDarkMode;
  final ValueChanged<bool> onThemeChanged;
  final String? message;

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _goToSignup() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            const SignupFlowPage(), // Replace with your signup page
      ),
    );
  }

  void _goToLogin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LoginPage(
          isDarkMode: widget.isDarkMode,
          onThemeChanged: widget.onThemeChanged,
          initialMessage: widget.message,
        ),
      ),
    );
  }

  /// Wraps [child] with a fade + slide-up reveal whose timing is staggered
  /// by [index] across the page's overall entrance animation.
  Widget _reveal(int index, Widget child) {
    final start = (index * 0.12).clamp(0.0, 0.7);
    final end = (start + 0.5).clamp(0.0, 1.0);
    final animation = CurvedAnimation(
      parent: _controller,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return Opacity(
          opacity: animation.value,
          child: Transform.translate(
            offset: Offset(0, (1 - animation.value) * 24),
            child: child,
          ),
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bgTop = isDark ? const Color(0xFF172026) : const Color(0xFFEAF5EE);
    final bgBottom = scheme.surface;
    final width = MediaQuery.sizeOf(context).width;
    final horizontalPadding = width > 700 ? 32.0 : 20.0;

    return Scaffold(
      backgroundColor: bgBottom,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[bgTop, bgBottom, bgBottom],
            stops: const <double>[0.0, 0.32, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Theme toggle stays fixed at the top, outside the scroll body.
              Padding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                child: Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    tooltip: widget.isDarkMode
                        ? 'Switch to light mode'
                        : 'Switch to dark mode',
                    onPressed: () => widget.onThemeChanged(!widget.isDarkMode),
                    icon: Icon(
                      widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalPadding,
                  ).copyWith(bottom: 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (widget.message != null) ...<Widget>[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: scheme.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              widget.message!,
                              style: TextStyle(color: scheme.onErrorContainer),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        const SizedBox(height: 4),
                        _reveal(0, _Hero(scheme: scheme)),
                        const SizedBox(height: 40),
                        _reveal(1, _EcosystemIllustration(scheme: scheme)),
                        const SizedBox(height: 44),
                        _reveal(
                          2,
                          _CallToAction(
                            scheme: scheme,
                            onGetStarted: _goToLogin,
                            onSignIn: _goToSignup,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Wordmark + headline + subtitle.
class _Hero extends StatelessWidget {
  const _Hero({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Full wordmark logo asset. Tinted with the theme's on-surface
        // color via ColorFiltered so it still reads correctly in dark mode
        // (the source PNG is a single-color mark on a transparent background).
        ColorFiltered(
          colorFilter: ColorFilter.mode(scheme.onSurface, BlendMode.srcIn),
          child: Image.asset(
            'assets/images/full_logo.png',
            height: 64,
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'business ecosystem',
          textAlign: TextAlign.center,
          style:
              AppThemes.poppins(
                context,
                fontSize: 8,
                fontWeight: FontWeight.w400,
              ).copyWith(
                color: scheme.onSurface.withValues(alpha: 0.55),
                letterSpacing: 1.4,
              ),
        ),
        const SizedBox(height: 28),
        Text(
          'Welcome to Shikela Shop',
          textAlign: TextAlign.center,
          style: AppThemes.poppins(
            context,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ).copyWith(color: scheme.onSurface, height: 1.25),
        ),
        const SizedBox(height: 6),
        Text(
          'Manage, grow, and scale your Shop.',
          textAlign: TextAlign.center,
          style:
              AppThemes.poppins(
                context,
                fontSize: 10,
                fontWeight: FontWeight.w400,
              ).copyWith(
                color: scheme.onSurface.withValues(alpha: 0.65),
                height: 1.5,
              ),
        ),
        SizedBox(height: 36),
      ],
    );
  }
}

/// Custom vector-style diagram: the shop owner at the center, connected to
/// the five sides of the ecosystem. Built entirely from Flutter primitives
/// so it inherits the app's theme colors and needs no external assets.
class _EcosystemIllustration extends StatelessWidget {
  const _EcosystemIllustration({required this.scheme});

  final ColorScheme scheme;

  static const _nodes = <_EcosystemNode>[
    _EcosystemNode(Icons.inventory_2_outlined, 'Suppliers', Alignment(-1, -1)),
    _EcosystemNode(Icons.campaign_outlined, 'Marketers', Alignment(1, -1)),
    _EcosystemNode(Icons.local_shipping_outlined, 'Couriers', Alignment(-1, 1)),
    _EcosystemNode(Icons.groups_outlined, 'Customers', Alignment(1, 1)),
    _EcosystemNode(Icons.payments_outlined, 'Payments', Alignment(0, -1.35)),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 260,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, 260);
          return Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: size,
                painter: _EcosystemLinesPainter(
                  nodes: _nodes,
                  color: scheme.primary.withValues(alpha: 0.28),
                ),
              ),
              for (final node in _nodes)
                Align(
                  alignment: node.alignment,
                  child: _EcosystemBadge(node: node, scheme: scheme),
                ),
              _ShopOwnerNode(scheme: scheme),
            ],
          );
        },
      ),
    );
  }
}

class _EcosystemNode {
  const _EcosystemNode(this.icon, this.label, this.alignment);

  final IconData icon;
  final String label;
  final Alignment alignment;
}

class _EcosystemLinesPainter extends CustomPainter {
  _EcosystemLinesPainter({required this.nodes, required this.color});

  final List<_EcosystemNode> nodes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final center = Offset(size.width / 2, size.height / 2);

    for (final node in nodes) {
      final target = Offset(
        center.dx + node.alignment.x * size.width / 2 * 0.86,
        center.dy + node.alignment.y * size.height / 2 * 0.86,
      );
      final control = Offset(
        (center.dx + target.dx) / 2 + (node.alignment.y * 14),
        (center.dy + target.dy) / 2 - (node.alignment.x * 14),
      );
      final path = Path()
        ..moveTo(center.dx, center.dy)
        ..quadraticBezierTo(control.dx, control.dy, target.dx, target.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EcosystemLinesPainter oldDelegate) => false;
}

class _ShopOwnerNode extends StatelessWidget {
  const _ShopOwnerNode({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: scheme.primary,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: 0.30),
                blurRadius: 24,
                spreadRadius: 2,
              ),
            ],
          ),
          child: Icon(Icons.storefront, color: scheme.onPrimary, size: 30),
        ),
        const SizedBox(height: 6),
        Text(
          'Your shop',
          style: AppThemes.poppins(
            context,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ).copyWith(color: scheme.onSurface.withValues(alpha: 0.7)),
        ),
      ],
    );
  }
}

class _EcosystemBadge extends StatelessWidget {
  const _EcosystemBadge({required this.node, required this.scheme});

  final _EcosystemNode node;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: scheme.surface,
            shape: BoxShape.circle,
            border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
            boxShadow: [
              BoxShadow(
                color: scheme.shadow.withValues(alpha: 0.06),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Icon(node.icon, color: scheme.primary, size: 18),
        ),
        const SizedBox(height: 4),
        Text(
          node.label,
          style: AppThemes.poppins(
            context,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ).copyWith(color: scheme.onSurface.withValues(alpha: 0.6)),
        ),
      ],
    );
  }
}

/// Primary "Get Started" button plus a secondary sign-in link.
/// Both keep the existing navigation behavior (pushing [LoginPage]).
class _CallToAction extends StatelessWidget {
  const _CallToAction({
    required this.scheme,
    required this.onGetStarted,
    required this.onSignIn,
  });

  final ColorScheme scheme;
  final VoidCallback onGetStarted;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _PressableButton(onTap: onGetStarted, scheme: scheme),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: onSignIn,
          child: RichText(
            text: TextSpan(
              text: 'Already have an account? ',
              style: AppThemes.poppins(
                context,
                fontSize: 13.5,
                fontWeight: FontWeight.w400,
              ).copyWith(color: scheme.onSurface.withValues(alpha: 0.6)),
              children: [
                TextSpan(
                  text: 'Sign In',
                  style: AppThemes.poppins(
                    context,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ).copyWith(color: scheme.primary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _PressableButton extends StatefulWidget {
  const _PressableButton({required this.onTap, required this.scheme});

  final VoidCallback onTap;
  final ColorScheme scheme;

  @override
  State<_PressableButton> createState() => _PressableButtonState();
}

class _PressableButtonState extends State<_PressableButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: widget.scheme.primary,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [
              BoxShadow(
                color: widget.scheme.primary.withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Text(
            'Get Started',
            textAlign: TextAlign.center,
            style: AppThemes.poppins(
              context,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ).copyWith(color: widget.scheme.onPrimary),
          ),
        ),
      ),
    );
  }
}
