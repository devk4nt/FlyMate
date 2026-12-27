import 'package:material_ui/material_ui.dart';

import '../../common/ui.dart';
import '../../design_system/design_system.dart';
import '../../services/analytics.dart';

/// 커뮤니티 가이드라인 동의 — 사용자 제작 콘텐츠 앱의 스토어 심사 필수 요건.
/// 로그인 후 최초 1회 동의해야 서비스를 이용할 수 있다.
class TermsConsentView extends StatelessWidget {
  const TermsConsentView({super.key, required this.onAgreed});

  final VoidCallback onAgreed;

  static const _guidelines = [
    (
      Icons.back_hand,
      '부적절한 콘텐츠 무관용',
      '모욕, 혐오, 음란, 불법 콘텐츠의 업로드를 금지해요. 위반 콘텐츠는 예고 없이 삭제돼요.',
    ),
    (
      Icons.person_off,
      '괴롭힘 금지',
      '다른 사용자에 대한 비방, 위협, 괴롭힘을 금지해요. 반복 위반 시 계정 이용이 제한돼요.',
    ),
    (
      Icons.report,
      '신고와 차단',
      '부적절한 콘텐츠는 신고할 수 있고, 사용자를 차단할 수 있어요. 신고된 콘텐츠는 24시간 내에 검토하고 조치해요.',
    ),
    (
      Icons.verified_user,
      '책임 있는 이용',
      '업로드하는 영상과 피드백에 대한 책임은 작성자 본인에게 있어요. 타인의 영상을 무단으로 공유하지 마세요.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TrackedScreen(
      name: Screens.termsConsent,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: FMSizing.formWidth),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        FMSpacing.lg,
                        FMSpacing.xxl,
                        FMSpacing.lg,
                        FMSpacing.lg,
                      ),
                      children: [
                        Text('커뮤니티 가이드라인', style: FMTypography.largeTitle),
                        const SizedBox(height: FMSpacing.sm),
                        Text(
                          'FlyMate는 모두가 안전하게 피드백을 주고받는 공간을 지향해요. 서비스를 이용하려면 아래 약관에 동의해 주세요.',
                          style: FMTypography.body.copyWith(
                            color: c.secondaryLabel,
                          ),
                        ),
                        for (final (icon, title, description) in _guidelines)
                          Padding(
                            padding: const EdgeInsets.only(top: FMSpacing.xl),
                            child: MergeSemantics(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: c.accent.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(
                                        FMRadius.sm,
                                      ),
                                    ),
                                    child: Icon(
                                      icon,
                                      size: FMSizing.iconMd,
                                      color: c.accent,
                                    ),
                                  ),
                                  const SizedBox(width: FMSpacing.sm),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          title,
                                          style: FMTypography.headline,
                                        ),
                                        const SizedBox(height: FMSpacing.xxs),
                                        Text(
                                          description,
                                          style: FMTypography.callout.copyWith(
                                            color: c.secondaryLabel,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(FMSpacing.md),
                    child: Column(
                      children: [
                        Text(
                          '동의하면 위 가이드라인을 지키기로 약속한 것으로 간주돼요.',
                          style: FMTypography.caption.copyWith(
                            color: c.secondaryLabel,
                          ),
                        ),
                        const SizedBox(height: FMSpacing.sm),
                        FMButton(title: '동의하고 시작하기', onPressed: onAgreed),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
