import 'package:material_ui/material_ui.dart';

import '../../core/extensions.dart';
import '../../domain/entities/study.dart';
import '../design_system/design_system.dart';
import 'mention_utils.dart';

/// 화면 아래에 붙는 댓글 입력창. [members]를 주면 `@` 입력 시 멘션 후보를 보여준다.
class MentionComposer extends StatelessWidget {
  const MentionComposer({
    super.key,
    required this.controller,
    this.focusNode,
    required this.hint,
    required this.maxLength,
    required this.isSubmitting,
    required this.onSubmit,
    this.members = const [],
    this.replyingTo,
    this.onReplyCancelled,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final String hint;
  final int maxLength;
  final bool isSubmitting;
  final ValueChanged<String> onSubmit;
  final List<StudyMember> members;

  /// 답글 대상 이름
  final String? replyingTo;
  final VoidCallback? onReplyCancelled;

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.background,
    child: SafeArea(
      top: false,
      child: ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) {
          final canSubmit = !value.text.isBlank && !isSubmitting;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              if (replyingTo case final name?) _replyBanner(context, name),
              ..._suggestions(context, value.text),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  FMSpacing.md,
                  FMSpacing.xs,
                  FMSpacing.xs,
                  FMSpacing.xs,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        focusNode: focusNode,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: maxLength,
                        style: FMTypography.feedBody,
                        decoration: InputDecoration(
                          hintText: hint,
                          counterText: '',
                          isDense: true,
                        ),
                      ),
                    ),
                    if (isSubmitting)
                      const Padding(
                        padding: EdgeInsets.all(FMSpacing.sm),
                        child: SizedBox.square(
                          dimension: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        tooltip: '댓글 등록',
                        iconSize: 32,
                        color: context.colors.accent,
                        onPressed: canSubmit
                            ? () => onSubmit(value.text.trim())
                            : null,
                        icon: const Icon(Icons.arrow_circle_up),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _replyBanner(BuildContext context, String name) => Padding(
    padding: const EdgeInsets.only(left: FMSpacing.md),
    child: Row(
      children: [
        Icon(Icons.reply, size: 16, color: context.colors.accent),
        const SizedBox(width: FMSpacing.xs),
        Expanded(
          child: Text(
            '$name님에게 답글 남기는 중',
            style: FMTypography.caption.copyWith(
              color: context.colors.secondaryLabel,
            ),
          ),
        ),
        IconButton(
          tooltip: '답글 취소',
          onPressed: onReplyCancelled,
          icon: const Icon(Icons.close, size: 18),
        ),
      ],
    ),
  );

  List<Widget> _suggestions(BuildContext context, String text) {
    final query = MentionUtils.activeQuery(text);
    if (query == null || members.isEmpty) return const [];
    final matches = MentionUtils.suggestions(query, members);
    final showsEveryone = MentionUtils.everyone.contains(query);
    if (matches.isEmpty && !showsEveryone) return const [];

    void complete(String name) {
      final completed = MentionUtils.complete(text, name);
      controller.value = TextEditingValue(
        text: completed,
        selection: TextSelection.collapsed(offset: completed.length),
      );
    }

    return [
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 176),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          children: [
            if (showsEveryone)
              ListTile(
                dense: true,
                leading: const CircleAvatar(
                  radius: 14,
                  child: Icon(Icons.groups, size: 16),
                ),
                title: Text(
                  '전체 (@${MentionUtils.everyone})',
                  style: FMTypography.feedBody,
                ),
                onTap: () => complete(MentionUtils.everyone),
              ),
            for (final member in matches)
              ListTile(
                dense: true,
                leading: FMProfileImage(
                  url: member.profileImageUrl,
                  name: member.userName,
                  size: 28,
                ),
                title: Text(member.userName, style: FMTypography.feedBody),
                onTap: () => complete(member.userName),
              ),
          ],
        ),
      ),
      const Divider(height: 1),
    ];
  }
}
