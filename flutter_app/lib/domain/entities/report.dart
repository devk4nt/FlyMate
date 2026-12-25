enum ReportTargetType {
  feedback('feedback'),
  user('user'),
  recruitPost('recruit_post'),
  recruitComment('recruit_comment'),
  quickFeedbackRequest('quick_feedback_request'),
  quickFeedbackReview('quick_feedback_review');

  const ReportTargetType(this.rawValue);
  final String rawValue;
}

enum ReportReason {
  spam('스팸/광고'),
  harassment('괴롭힘/욕설'),
  inappropriateContent('부적절한 내용'),
  misinformation('잘못된 정보'),
  other('기타');

  const ReportReason(this.displayText);
  final String displayText;
}
