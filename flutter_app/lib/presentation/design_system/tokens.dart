import 'package:material_ui/material_ui.dart';

abstract final class FMSpacing {
  static const xxxs = 2.0;
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 20.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const xxxl = 40.0;
}

abstract final class FMRadius {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 18.0;
  static const hero = 22.0;
}

abstract final class FMSizing {
  static const iconXs = 12.0;
  static const iconSm = 16.0;
  static const iconMd = 20.0;
  static const iconLg = 32.0;
  static const iconXl = 44.0;
  static const iconHero = 48.0;
  static const formWidth = 640.0;
  static const contentWidth = 760.0;
}

/// 역할(semantic role) 기반 색상. 라이트/다크를 [ThemeExtension]으로 제공한다.
///
/// 팔레트는 3색으로 결정한다 — navy(제목·CTA), sky(보조 액센트), coral(성취 포인트).
@immutable
class FMColors extends ThemeExtension<FMColors> {
  const FMColors._({
    required this.brandTitle,
    required this.primaryAction,
    required this.onPrimaryAction,
    required this.accent,
    required this.supportAccent,
    required this.supportSurface,
    required this.attention,
    required this.destructive,
    required this.destructiveSurface,
    required this.destructiveBorder,
    required this.canvas,
    required this.background,
    required this.secondaryBackground,
    required this.elevatedBackground,
    required this.label,
    required this.secondaryLabel,
    required this.border,
  });

  static const navy = Color(0xFF051766);
  static const sky = Color(0xFF4AA9D8);
  static const coral = Color(0xFFFF7F9F);
  static const ocean = Color(0xFF306DA6);
  static const success = Color(0xFF1FAB6B);
  static const warning = Color(0xFFF5941F);
  static const destructiveFill = Color(0xFFC73545);

  /// 흰 글자용 고대비 브랜드 표면
  static const brandGradient = LinearGradient(
    colors: [ocean, navy],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  final Color brandTitle;
  final Color primaryAction;
  final Color onPrimaryAction;
  final Color accent;
  final Color supportAccent;
  final Color supportSurface;
  final Color attention;
  final Color destructive;
  final Color destructiveSurface;
  final Color destructiveBorder;
  final Color canvas;
  final Color background;
  final Color secondaryBackground;
  final Color elevatedBackground;
  final Color label;
  final Color secondaryLabel;
  final Color border;

  static const light = FMColors._(
    brandTitle: navy,
    primaryAction: navy,
    onPrimaryAction: Colors.white,
    accent: sky,
    supportAccent: sky,
    supportSurface: Color(0xFFEBF7FF),
    attention: Color(0xFFB54070),
    destructive: Color(0xFFC73645),
    destructiveSurface: Color(0xFFFCEDF0),
    destructiveBorder: Color(0xFFF2B8BF),
    canvas: Color(0xFFFBFCFD),
    background: Colors.white,
    secondaryBackground: Color(0xFFF2F2F7),
    elevatedBackground: Colors.white,
    label: Colors.black,
    secondaryLabel: Color(0x993C3C43),
    border: Color(0x4A3C3C43),
  );

  static const dark = FMColors._(
    brandTitle: Color(0xFFABDBF5),
    primaryAction: sky,
    onPrimaryAction: navy,
    accent: Color(0xFF8DD7EE),
    supportAccent: Color(0xFF8CD6ED),
    supportSurface: Color(0xFF12293B),
    attention: Color(0xFFFF9CB5),
    destructive: Color(0xFFFF6B78),
    destructiveSurface: Color(0xFF36171C),
    destructiveBorder: Color(0xFF6B2B33),
    canvas: Color(0xFF0B0B0D),
    background: Colors.black,
    secondaryBackground: Color(0xFF1C1C1E),
    elevatedBackground: Color(0xFF1C1C1E),
    label: Colors.white,
    secondaryLabel: Color(0x99EBEBF5),
    border: Color(0x99545458),
  );

  @override
  FMColors copyWith() => this;

  @override
  FMColors lerp(FMColors? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Pretendard 타이포그래피. 시스템 글자 크기 설정은 Flutter의 TextScaler가 반영한다.
abstract final class FMTypography {
  static const fontFamily = 'Pretendard';

  static TextStyle _style(double size, FontWeight weight) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    fontWeight: weight,
    height: 1.35,
  );

  static final heroTitle = _style(28, FontWeight.w700);
  static final largeTitle = _style(22, FontWeight.w600);
  static final title = _style(20, FontWeight.w600);
  static final headline = _style(17, FontWeight.w600);
  static final body = _style(17, FontWeight.w400);
  static final callout = _style(16, FontWeight.w400);
  static final authorName = _style(15, FontWeight.w600);
  static final feedBody = _style(15, FontWeight.w400);
  static final caption = _style(12, FontWeight.w400);
  static final captionStrong = _style(12, FontWeight.w600);
  static final caption2 = _style(11, FontWeight.w400);
  static final eyebrow = _style(11, FontWeight.w600);
}

extension FMThemeContext on BuildContext {
  FMColors get colors => Theme.of(this).extension<FMColors>()!;
}

abstract final class FMTheme {
  static final light = _build(Brightness.light, FMColors.light);
  static final dark = _build(Brightness.dark, FMColors.dark);

  static ThemeData _build(Brightness brightness, FMColors c) {
    final scheme = ColorScheme.fromSeed(
      seedColor: FMColors.navy,
      brightness: brightness,
      primary: c.primaryAction,
      onPrimary: c.onPrimaryAction,
      secondary: c.supportAccent,
      error: c.destructive,
      surface: c.background,
      onSurface: c.label,
      onSurfaceVariant: c.secondaryLabel,
      outlineVariant: c.border,
    );
    final radius = BorderRadius.circular(FMRadius.md);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: color, width: width),
        );
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: FMTypography.fontFamily,
      scaffoldBackgroundColor: c.canvas,
      extensions: [c],
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.brandTitle,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: FMTypography.headline.copyWith(color: c.label),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.secondaryBackground,
        hintStyle: FMTypography.callout.copyWith(color: c.secondaryLabel),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FMSpacing.sm,
          vertical: FMSpacing.sm,
        ),
        border: border(c.border),
        enabledBorder: border(c.border.withValues(alpha: 0.2)),
        focusedBorder: border(c.primaryAction, 2),
        errorBorder: border(c.destructive, 2),
        focusedErrorBorder: border(c.destructive, 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.background,
        indicatorColor: c.supportSurface,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => FMTypography.caption2.copyWith(
            fontWeight: FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? c.primaryAction
                : c.secondaryLabel,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? c.primaryAction
                : c.secondaryLabel,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 0.5),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
    );
  }
}
