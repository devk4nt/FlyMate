import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final content = Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const FMAppIcon(size: 176),
          const SizedBox(height: FMSpacing.xl),
          Text(
            'FlyMate',
            style: FMTypography.largeTitle.copyWith(
              fontSize: 42,
              color: c.brandTitle,
            ),
          ),
          const SizedBox(height: FMSpacing.xs),
          Text(
            '함께 연습하고, 더 자신 있게',
            style: FMTypography.callout.copyWith(color: c.secondaryLabel),
          ),
        ],
      ),
    );
    return Semantics(
      label: 'FlyMate 시작 중',
      excludeSemantics: true,
      child: Material(
        color: c.canvas,
        child: MediaQuery.disableAnimationsOf(context)
            ? content
            : TweenAnimationBuilder(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, value, child) => Opacity(
                  opacity: value,
                  child: Transform.scale(
                    scale: 0.86 + 0.14 * value,
                    child: child,
                  ),
                ),
                child: content,
              ),
      ),
    );
  }
}
