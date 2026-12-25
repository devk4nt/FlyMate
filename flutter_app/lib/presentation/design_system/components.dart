import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_error.dart';
import '../../core/loading_state.dart';
import 'tokens.dart';

// MARK: - Button

enum FMButtonStyle { primary, secondary, destructive, text }

class FMButton extends StatelessWidget {
  const FMButton({
    super.key,
    required this.title,
    required this.onPressed,
    this.style = FMButtonStyle.primary,
    this.icon,
    this.isLoading = false,
    this.expand = true,
  });

  final String title;

  /// null이면 비활성 상태로 표시한다.
  final VoidCallback? onPressed;
  final FMButtonStyle style;
  final IconData? icon;
  final bool isLoading;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (background, foreground) = switch (style) {
      .primary => (c.primaryAction, c.onPrimaryAction),
      .secondary => (c.background, c.brandTitle),
      .destructive => (FMColors.destructiveFill, Colors.white),
      .text => (Colors.transparent, c.primaryAction),
    };
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (isLoading)
          Padding(
            padding: const EdgeInsets.only(right: FMSpacing.xs),
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: foreground,
              ),
            ),
          )
        else if (icon != null)
          Padding(
            padding: const EdgeInsets.only(right: FMSpacing.xs),
            child: Icon(icon, size: FMSizing.iconMd),
          ),
        Flexible(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    return Opacity(
      opacity: onPressed == null && !isLoading ? 0.5 : 1,
      child: TextButton(
        onPressed: isLoading ? null : onPressed,
        style: TextButton.styleFrom(
          backgroundColor: background,
          disabledBackgroundColor: background,
          foregroundColor: foreground,
          disabledForegroundColor: foreground,
          textStyle: FMTypography.headline,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: FMSpacing.md),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(FMRadius.md),
            side: style == .secondary
                ? BorderSide(color: c.supportAccent.withValues(alpha: 0.42))
                : BorderSide.none,
          ),
        ),
        child: child,
      ),
    );
  }
}

// MARK: - Card

class FMCard extends StatelessWidget {
  const FMCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(FMSpacing.md),
    this.color,
    this.borderColor,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final radius = BorderRadius.circular(FMRadius.lg);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: FMColors.navy.withValues(alpha: 0.055),
            blurRadius: 16,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: color ?? c.elevatedBackground,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: borderColor ?? c.supportAccent.withValues(alpha: 0.2),
            width: 0.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class FMAppIcon extends StatelessWidget {
  const FMAppIcon({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: Image.asset(
        'assets/images/app_icon.png',
        width: size,
        height: size,
        cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      ),
    ),
  );
}

// MARK: - Badges

class FMCountBadge extends StatelessWidget {
  const FMCountBadge({super.key, required this.count, this.child});

  final int count;
  final Widget? child;

  @override
  Widget build(BuildContext context) => Badge(
    isLabelVisible: count > 0,
    label: Text(count > 99 ? '99+' : '$count'),
    backgroundColor: context.colors.primaryAction,
    textColor: context.colors.onPrimaryAction,
    child: child,
  );
}

/// 카테고리·상태 표시용 캡슐 라벨
class FMTag extends StatelessWidget {
  const FMTag(this.text, {super.key, this.color, this.icon});

  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? context.colors.supportAccent;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: FMSpacing.xs,
          vertical: FMSpacing.xxxs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: FMSizing.iconXs, color: color),
              const SizedBox(width: FMSpacing.xxxs),
            ],
            Flexible(
              child: Text(
                text,
                style: FMTypography.captionStrong.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 현직자 인증된 사용자 ID 집합을 하위 트리에 전파한다.
class VerifiedUsersScope extends InheritedWidget {
  const VerifiedUsersScope({
    super.key,
    required this.userIds,
    required super.child,
  });

  final Set<String> userIds;

  static bool isVerified(BuildContext context, String? userId) =>
      userId != null &&
      (context
              .dependOnInheritedWidgetOfExactType<VerifiedUsersScope>()
              ?.userIds
              .contains(userId) ??
          false);

  @override
  bool updateShouldNotify(VerifiedUsersScope oldWidget) =>
      userIds != oldWidget.userIds;
}

/// 작성자 이름 옆 현직자 인증 뱃지. 인증되지 않은 사용자는 아무것도 그리지 않는다.
class FMVerifiedBadge extends StatelessWidget {
  const FMVerifiedBadge({super.key, required this.userId});

  final String? userId;

  @override
  Widget build(BuildContext context) =>
      VerifiedUsersScope.isVerified(context, userId)
      ? Padding(
          padding: const EdgeInsets.only(left: FMSpacing.xxs),
          child: Icon(
            Icons.verified,
            size: 14,
            color: context.colors.accent,
            semanticLabel: '현직자 인증됨',
          ),
        )
      : const SizedBox.shrink();
}

// MARK: - Profile

class FMProfileImage extends StatelessWidget {
  const FMProfileImage({
    super.key,
    required this.url,
    this.name,
    this.size = 32,
  });

  final String? url;
  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final initial = name?.characters.firstOrNull;
    final placeholder = ColoredBox(
      color: c.accent.withValues(alpha: 0.12),
      child: Center(
        child: initial == null
            ? Icon(Icons.person, size: size * 0.6, color: c.secondaryLabel)
            : Text(
                initial,
                textScaler: TextScaler.noScaling,
                style: FMTypography.headline.copyWith(
                  fontSize: size * 0.45,
                  color: c.accent,
                  height: 1,
                ),
              ),
      ),
    );
    return ExcludeSemantics(
      child: ClipOval(
        child: SizedBox.square(
          dimension: size,
          child: url == null
              ? placeholder
              : CachedNetworkImage(
                  imageUrl: url!,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => placeholder,
                  errorWidget: (_, _, _) => placeholder,
                ),
        ),
      ),
    );
  }
}

/// 작성자의 프로필 이미지와 이름을 표시하고 활동 내역을 여는 버튼
class FMUserProfileButton extends StatelessWidget {
  const FMUserProfileButton({
    super.key,
    required this.url,
    required this.name,
    this.userId,
    this.imageSize = 28,
    this.onTap,
  });

  final String? url;
  final String name;
  final String? userId;
  final double imageSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    label: '$name 프로필',
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(FMRadius.sm),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FMProfileImage(url: url, name: name, size: imageSize),
          const SizedBox(width: FMSpacing.xs),
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: FMTypography.authorName.copyWith(
                color: context.colors.label,
              ),
            ),
          ),
          FMVerifiedBadge(userId: userId),
        ],
      ),
    ),
  );
}

// MARK: - Thumbnail

class FMThumbnail extends StatelessWidget {
  const FMThumbnail({
    super.key,
    required this.url,
    this.duration,
    this.aspectRatio = 1.85,
    this.showsPlayIcon = true,
  });

  final String? url;
  final String? duration;
  final double aspectRatio;
  final bool showsPlayIcon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            FMColors.ocean.withValues(alpha: 0.18),
            FMColors.navy.withValues(alpha: 0.18),
          ],
        ),
      ),
      child: Icon(
        Icons.videocam,
        size: 30,
        color: c.accent.withValues(alpha: 0.5),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(FMRadius.md),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url case final url?)
              url.startsWith('assets/')
                  ? Image.asset(url, fit: BoxFit.cover)
                  : CachedNetworkImage(
                      imageUrl: url,
                      fit: BoxFit.cover,
                      placeholder: (_, _) =>
                          ColoredBox(color: c.secondaryBackground),
                      errorWidget: (_, _, _) => fallback,
                    )
            else
              fallback,
            if (showsPlayIcon)
              const Center(
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.black38,
                  child: Icon(Icons.play_arrow_rounded, color: Colors.white),
                ),
              ),
            if (duration case final duration?)
              Positioned(
                right: FMSpacing.xs,
                bottom: FMSpacing.xs,
                child: DecoratedBox(
                  decoration: const ShapeDecoration(
                    color: Colors.black54,
                    shape: StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: FMSpacing.xs,
                      vertical: FMSpacing.xxxs,
                    ),
                    child: Text(
                      duration,
                      style: FMTypography.captionStrong.copyWith(
                        color: Colors.white,
                      ),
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

// MARK: - Empty / Error / Loading

class FMEmptyState extends StatelessWidget {
  const FMEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actionTitle,
    this.onAction,
    this.tint,
  });

  final IconData icon;
  final String title;
  final String description;
  final String? actionTitle;
  final VoidCallback? onAction;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = this.tint ?? c.supportAccent;
    return Padding(
      padding: const EdgeInsets.all(FMSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ExcludeSemantics(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: tint.withValues(alpha: 0.12),
              child: Icon(icon, size: 40, color: tint),
            ),
          ),
          const SizedBox(height: FMSpacing.md),
          Text(
            title,
            textAlign: TextAlign.center,
            style: FMTypography.headline.copyWith(color: c.label),
          ),
          const SizedBox(height: FMSpacing.xs),
          Text(
            description,
            textAlign: TextAlign.center,
            style: FMTypography.callout.copyWith(color: c.secondaryLabel),
          ),
          if (actionTitle case final actionTitle?) ...[
            const SizedBox(height: FMSpacing.lg),
            FMButton(title: actionTitle, onPressed: onAction, expand: false),
          ],
        ],
      ),
    );
  }
}

class FMErrorView extends StatelessWidget {
  const FMErrorView({super.key, required this.error, required this.onRetry});

  final AppError error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final (icon, title, tint) = switch (error) {
      NetworkError() => (Icons.wifi_off, '네트워크 오류', FMColors.warning),
      BusinessError() => (Icons.warning, '요청 실패', context.colors.destructive),
      UnexpectedError() => (
        Icons.error,
        '예상치 못한 오류',
        context.colors.destructive,
      ),
    };
    return FMEmptyState(
      icon: icon,
      title: title,
      description: error.message,
      tint: tint,
      actionTitle: '다시 시도',
      onAction: onRetry,
    );
  }
}

/// 로딩 자리표시자. 접근성 '동작 줄이기' 설정에서는 애니메이션하지 않는다.
class FMSkeleton extends StatefulWidget {
  const FMSkeleton({
    super.key,
    this.width,
    required this.height,
    this.radius = FMRadius.sm,
  });

  /// 카드형 목록의 로딩 화면
  static Widget cardList({int count = 3}) => ListView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(FMSpacing.md),
    children: [
      for (var i = 0; i < count; i++)
        const Padding(
          padding: EdgeInsets.only(bottom: FMSpacing.sm),
          child: FMSkeleton(height: 132, radius: FMRadius.lg),
        ),
    ],
  );

  final double? width;
  final double height;
  final double radius;

  @override
  State<FMSkeleton> createState() => _FMSkeletonState();
}

class _FMSkeletonState extends State<FMSkeleton>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
    value: 1,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: '로딩 중',
    child: FadeTransition(
      opacity: _controller,
      child: Container(
        width: widget.width ?? double.infinity,
        height: widget.height,
        decoration: BoxDecoration(
          color: context.colors.label.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    ),
  );
}

/// [LoadingState]의 네 가지 경우를 표준 화면으로 매핑한다.
class LoadingStateView<T> extends StatelessWidget {
  const LoadingStateView({
    super.key,
    required this.state,
    required this.onRetry,
    required this.builder,
    this.loading,
  });

  final LoadingState<T> state;
  final VoidCallback onRetry;
  final Widget Function(T value) builder;
  final Widget? loading;

  @override
  Widget build(BuildContext context) => switch (state) {
    Idle<T>() || Loading<T>() => loading ?? FMSkeleton.cardList(),
    Loaded<T>(:final value) => builder(value),
    Failed<T>(:final error) => Center(
      child: SingleChildScrollView(
        child: FMErrorView(error: error, onRetry: onRetry),
      ),
    ),
  };
}

/// 당겨서 새로고침이 항상 동작하도록 빈 화면도 스크롤 가능하게 감싼다.
class FMScrollableFill extends StatelessWidget {
  const FMScrollableFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: constraints.maxHeight),
        child: Center(child: child),
      ),
    ),
  );
}

/// 목록 끝에 놓으면 화면에 나타날 때 다음 페이지를 요청한다.
class FMLoadMoreIndicator extends StatefulWidget {
  const FMLoadMoreIndicator({super.key, required this.onVisible});

  final VoidCallback onVisible;

  @override
  State<FMLoadMoreIndicator> createState() => _FMLoadMoreIndicatorState();
}

class _FMLoadMoreIndicatorState extends State<FMLoadMoreIndicator> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onVisible();
    });
  }

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(FMSpacing.lg),
    child: Center(child: CircularProgressIndicator()),
  );
}

// MARK: - Text input

class FMTextField extends StatelessWidget {
  const FMTextField({
    super.key,
    required this.title,
    required this.placeholder,
    required this.onChanged,
    this.controller,
    this.initialValue,
    this.errorMessage,
    this.maxLength,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters = const [],
    this.obscureText = false,
    this.autofocus = false,
  });

  final String title;
  final String placeholder;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final String? initialValue;
  final String? errorMessage;
  final int? maxLength;
  final int minLines;
  final int? maxLines;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter> inputFormatters;
  final bool obscureText;
  final bool autofocus;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: FMSpacing.xxs),
          child: Text(
            title,
            style: FMTypography.caption.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
        ),
      TextFormField(
        controller: controller,
        initialValue: initialValue,
        onChanged: onChanged,
        maxLength: maxLength,
        minLines: minLines,
        maxLines: maxLines,
        keyboardType:
            keyboardType ?? (maxLines == 1 ? null : TextInputType.multiline),
        textCapitalization: textCapitalization,
        inputFormatters: inputFormatters,
        obscureText: obscureText,
        autofocus: autofocus,
        style: FMTypography.callout,
        decoration: InputDecoration(
          hintText: placeholder,
          errorText: errorMessage,
          errorMaxLines: 2,
        ),
      ),
    ],
  );
}

/// `@이름` 멘션을 강조 표시하는 컨트롤러
class MentionTextController extends TextEditingController {
  MentionTextController({super.text});

  static final _mention = RegExp(r'@\S+');

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => TextSpan(style: style, children: mentionSpans(context, text));

  static List<TextSpan> mentionSpans(BuildContext context, String text) {
    final highlight = TextStyle(
      color: context.colors.accent,
      fontWeight: FontWeight.w600,
    );
    final spans = <TextSpan>[];
    text.splitMapJoin(
      _mention,
      onMatch: (m) {
        spans.add(TextSpan(text: m[0], style: highlight));
        return '';
      },
      onNonMatch: (s) {
        spans.add(TextSpan(text: s));
        return '';
      },
    );
    return spans;
  }
}

/// 멘션을 강조한 본문 텍스트
class FMMentionText extends StatelessWidget {
  const FMMentionText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(children: MentionTextController.mentionSpans(context, text)),
    maxLines: maxLines,
    overflow: maxLines == null ? null : TextOverflow.ellipsis,
    style: style ?? FMTypography.feedBody.copyWith(color: context.colors.label),
  );
}

// MARK: - Feedback to user

enum ToastType { success, error, info }

/// 화면에 잠깐 표시되는 안내 메시지
void showToast(
  BuildContext context,
  String message, {
  ToastType type = ToastType.info,
}) {
  final (icon, color) = switch (type) {
    .success => (Icons.check_circle, FMColors.success),
    .error => (Icons.cancel, const Color(0xFFFF6B78)),
    .info => (Icons.info, FMColors.sky),
  };
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 3),
        content: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: FMSpacing.xs),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// 확인을 누르면 true를 반환하는 다이얼로그
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmTitle,
  String cancelTitle = '취소',
  bool isDestructive = false,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: FMTypography.headline),
        content: message == null
            ? null
            : Text(message, style: FMTypography.feedBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(cancelTitle),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: isDestructive
                ? TextButton.styleFrom(
                    foregroundColor: context.colors.destructive,
                  )
                : null,
            child: Text(confirmTitle),
          ),
        ],
      ),
    ) ??
    false;

/// 키보드 높이를 피하는 전체 높이 바텀 시트
Future<T?> showFMSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = true,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: isDismissible,
  enableDrag: isDismissible,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: builder(context),
  ),
);

/// 섹션 제목 + 선택적 후행 위젯
class FMSectionHeader extends StatelessWidget {
  const FMSectionHeader(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: FMSpacing.xs),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: FMTypography.headline.copyWith(
                color: context.colors.brandTitle,
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
