import 'package:flutter/material.dart';
import 'package:shop_manager/theme/app_themes.dart';

/// Shared visual language for onboarding / feature-tutorial carousels.
/// Used by both the supplier-import tutorial and the add-product tutorial
/// so every "here's how this works" moment in the app looks and feels
/// the same, instead of each screen inventing its own version.
class TutorialSlideData {
  const TutorialSlideData({
    required this.icon,
    required this.eyebrow,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String eyebrow;
  final String title;
  final String body;
}

class TutorialCarousel extends StatefulWidget {
  const TutorialCarousel({
    super.key,
    required this.slides,
    required this.onFinish,
    this.finishLabel = 'Get started',
  });

  final List<TutorialSlideData> slides;
  final VoidCallback onFinish;
  final String finishLabel;

  @override
  State<TutorialCarousel> createState() => _TutorialCarouselState();
}

class _TutorialCarouselState extends State<TutorialCarousel> {
  final PageController _controller = PageController();
  int _page = 0;

  bool get _isLast => _page == widget.slides.length - 1;

  void _next() {
    if (_isLast) {
      widget.onFinish();
      return;
    }
    _controller.nextPage(duration: const Duration(milliseconds: 340), curve: Curves.easeOutCubic);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // Story-style progress track — reads at a glance how far through
        // the tutorial you are, instead of easy-to-miss dots.
        Row(
          children: List<Widget>.generate(widget.slides.length, (int i) {
            final bool done = i <= _page;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: i == widget.slides.length - 1 ? 0 : 6),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  height: 4,
                  decoration: BoxDecoration(
                    color: done ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 2),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: widget.onFinish,
            style: TextButton.styleFrom(foregroundColor: scheme.onSurfaceVariant),
            child: const Text('Skip'),
          ),
        ),
        SizedBox(
          height: 268,
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.slides.length,
            onPageChanged: (int i) => setState(() => _page = i),
            itemBuilder: (BuildContext context, int i) => _SlideView(slide: widget.slides[i]),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _next,
            style: ElevatedButton.styleFrom(
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  _isLast ? widget.finishLabel : 'Next',
                  style: AppThemes.poppins(context, fontSize: 15, fontWeight: FontWeight.w700, color: scheme.onPrimary),
                ),
                const SizedBox(width: 6),
                Icon(_isLast ? Icons.check_rounded : Icons.arrow_forward_rounded, size: 18, color: scheme.onPrimary),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});
  final TutorialSlideData slide;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          height: 104,
          width: 104,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primary.withValues(alpha: 0.08)),
              ),
              Container(
                width: 78,
                height: 78,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[scheme.primary, scheme.primary.withValues(alpha: 0.75)],
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(color: scheme.primary.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8)),
                  ],
                ),
                child: Icon(slide.icon, size: 34, color: scheme.onPrimary),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          slide.eyebrow.toUpperCase(),
          style: AppThemes.poppins(context, fontSize: 10.5, fontWeight: FontWeight.w700, color: scheme.primary)
              .copyWith(letterSpacing: 1.1),
        ),
        const SizedBox(height: 6),
        Text(
          slide.title,
          textAlign: TextAlign.center,
          style: AppThemes.poppins(context, fontSize: 18, fontWeight: FontWeight.w700, color: scheme.onSurface),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text(
            slide.body,
            textAlign: TextAlign.center,
            style: AppThemes.poppins(context, fontSize: 13, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant)
                .copyWith(height: 1.45),
          ),
        ),
      ],
    );
  }
}