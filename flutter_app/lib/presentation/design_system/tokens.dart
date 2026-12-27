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

  /// 입력칸·배너. 카드와 같은 폭으로 겹쳐 서므로 모서리도 같다.
  static const md = 14.0;

  /// 카드 한 장
  static const lg = 14.0;

  /// 바닥에서 올라오는 시트의 윗모서리
  static const sheet = 16.0;

  /// 온보딩 그림판, 로고
  static const hero = 24.0;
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
/// 크루당과 같은 무채색 화면이다 — 검정([ink])과 회색 면([surface])만 쓰고,
/// 색은 상태(완료·대기·삭제)와 사용자 콘텐츠에만 남긴다.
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
    required this.success,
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

  /// 글자·아이콘·채운 버튼
  static const ink = Color(0xFF000000);

  /// 카드·입력칸·칩의 회색 면
  static const surface = Color(0xFFEFEFEF);

  /// 점·구분선처럼 [surface]보다 한 단계 짙은 회색. 글자는 올리지 않는다.
  static const muted = Color(0xFFD1D1D6);

  /// 보조 글자. 흰 바탕 6.35:1, [surface] 위 5.52:1
  static const subtle = Color(0xFF5F5F64);

  static const _success = Color(0xFF0F766E);
  static const _warning = Color(0xFF9A3412);
  static const destructiveFill = Color(0xFFB91C1C);

  final Color brandTitle;
  final Color primaryAction;
  final Color onPrimaryAction;
  final Color accent;
  final Color supportAccent;
  final Color supportSurface;
  final Color attention;
  final Color success;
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
    brandTitle: ink,
    primaryAction: ink,
    onPrimaryAction: Colors.white,
    accent: ink,
    supportAccent: ink,
    supportSurface: surface,
    attention: _warning,
    success: _success,
    destructive: destructiveFill,
    destructiveSurface: Color(0xFFFEF2F2),
    destructiveBorder: Color(0xFFFECACA),
    canvas: Colors.white,
    background: Colors.white,
    secondaryBackground: surface,
    elevatedBackground: surface,
    label: ink,
    secondaryLabel: subtle,
    border: muted,
  );

  static const dark = FMColors._(
    brandTitle: Colors.white,
    primaryAction: Colors.white,
    onPrimaryAction: ink,
    accent: Colors.white,
    supportAccent: Colors.white,
    supportSurface: Color(0xFF1C1C1E),
    attention: Color(0xFFFDBA74),
    success: Color(0xFF5EEAD4),
    destructive: Color(0xFFFF6B78),
    destructiveSurface: Color(0xFF36171C),
    destructiveBorder: Color(0xFF6B2B33),
    canvas: ink,
    background: ink,
    secondaryBackground: Color(0xFF1C1C1E),
    elevatedBackground: Color(0xFF1C1C1E),
    label: Colors.white,
    secondaryLabel: Color(0xFFA1A1A8),
    border: Color(0xFF3A3A3C),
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

  static TextStyle _style(
    double size,
    FontWeight weight, [
    double letterSpacing = 0,
  ]) => TextStyle(
    fontFamily: fontFamily,
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    height: 1.35,
  );

  /// 탭 첫 화면·온보딩의 큰 제목
  static final heroTitle = _style(32, FontWeight.w700, -1);

  /// 시트 제목
  static final largeTitle = _style(22, FontWeight.w700, -0.4);

  /// 본문 섹션 제목
  static final title = _style(20, FontWeight.w700, -0.4);
  static final headline = _style(17, FontWeight.w600, -0.2);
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
      seedColor: FMColors.ink,
      dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      brightness: brightness,
      primary: c.primaryAction,
      onPrimary: c.onPrimaryAction,
      secondary: c.supportAccent,
      onSecondary: c.onPrimaryAction,
      secondaryContainer: c.border,
      onSecondaryContainer: c.label,
      error: c.destructive,
      surface: c.background,
      onSurface: c.label,
      onSurfaceVariant: c.secondaryLabel,
      outline: c.secondaryLabel,
      outlineVariant: c.border,
    );
    final radius = BorderRadius.circular(FMRadius.md);
    final cardShape = RoundedRectangleBorder(borderRadius: radius);
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(borderRadius: radius, borderSide: side);
    // 고른 쪽만 검정으로 채운다
    final selectedFill = WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.selected)
          ? c.primaryAction
          : c.secondaryBackground,
    );
    final selectedInk = WidgetStateColor.resolveWith(
      (states) =>
          states.contains(WidgetState.selected) ? c.onPrimaryAction : c.label,
    );
    // 떠 있는 메뉴·다이얼로그는 회색 카드 위에서도 갈리도록 바탕을 달리한다
    final overlay = brightness == Brightness.light
        ? c.background
        : const Color(0xFF2C2C2E);
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: FMTypography.fontFamily,
      scaffoldBackgroundColor: c.canvas,
      extensions: [c],
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (_) =>
            const Icon(Icons.arrow_back_ios_new, size: FMSizing.iconMd),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: c.canvas,
        foregroundColor: c.label,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: FMTypography.headline.copyWith(color: c.label),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.secondaryBackground,
        hintStyle: FMTypography.callout.copyWith(color: c.secondaryLabel),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: FMSpacing.md,
          vertical: FMSpacing.sm,
        ),
        border: border(),
        enabledBorder: border(),
        focusedBorder: border(BorderSide(color: c.primaryAction, width: 1.5)),
        errorBorder: border(BorderSide(color: c.destructive, width: 1.5)),
        focusedErrorBorder: border(
          BorderSide(color: c.destructive, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: const StadiumBorder()),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          backgroundColor: selectedFill,
          foregroundColor: selectedInk,
          side: const WidgetStatePropertyAll(BorderSide.none),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
        ),
      ),
      chipTheme: ChipThemeData(
        color: selectedFill,
        labelStyle: FMTypography.feedBody.copyWith(
          color: selectedInk,
          fontWeight: FontWeight.w500,
        ),
        iconTheme: IconThemeData(color: c.label, size: FMSizing.iconSm),
        showCheckmark: false,
        side: BorderSide.none,
        shape: const StadiumBorder(),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.primaryAction
              : c.border,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.onPrimaryAction
              : Colors.white,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: overlay,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(overlay),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(cardShape),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: overlay,
        surfaceTintColor: Colors.transparent,
        shape: cardShape,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.background,
        surfaceTintColor: Colors.transparent,
        indicatorColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => FMTypography.caption2.copyWith(
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
            color: states.contains(WidgetState.selected)
                ? c.label
                : c.secondaryLabel,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? c.label
                : c.secondaryLabel,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.canvas,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: c.border,
        dragHandleSize: const Size(36, 5),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(FMRadius.sheet),
          ),
        ),
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 0.5),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1C1C1E),
        contentTextStyle: FMTypography.feedBody.copyWith(color: Colors.white),
        shape: cardShape,
      ),
    );
  }
}
