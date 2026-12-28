import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';

import '../../../domain/entities/feedback.dart';
import 'video_session.dart';

/// 재생 위치에 맞춰 지금 보여줄 피드백을 고른다.
///
/// 피드백은 장면을 본 뒤에 남기므로, 남긴 시점보다 [lead]만큼 먼저 보여주고
/// 이동할 때도 그만큼 앞에서 재생을 시작한다.
class FeedbackCues extends ChangeNotifier {
  FeedbackCues(this._session) : _position = _session.position {
    _session.addListener(_onTick);
  }

  static const lead = Duration(seconds: 2);

  /// 남긴 시점이 지난 뒤에도 카드를 남겨 두는 시간
  static const _linger = Duration(seconds: 5);

  /// 시점이 몰려 있어도 한 건을 최소한 이만큼은 보여준다
  static const _minimumStay = Duration(seconds: 3);

  /// 한 번에 이보다 많이 움직이면 재생이 아니라 이동으로 본다
  static const _jump = Duration(milliseconds: 1500);

  final VideoSession _session;
  List<Feedback> _feedbacks = const [];
  Duration _position;

  /// 마지막으로 보여준 피드백. 카드를 숨긴 뒤에도 다음 차례를 알기 위해 기억한다.
  String? _lastId;
  Duration _shownAt = Duration.zero;
  var _isVisible = false;

  int get _lastIndex => _feedbacks.indexWhere((f) => f.id == _lastId);

  /// 시점 순으로 정렬된 대상 피드백
  List<Feedback> get feedbacks => _feedbacks;

  set feedbacks(List<Feedback> value) {
    if (const ListEquality<Feedback>().equals(value, _feedbacks)) return;
    _feedbacks = value;
    if (_lastIndex < 0) _syncTo(_position);
    notifyListeners();
  }

  /// 지금 보여줄 피드백. 없으면 null
  Feedback? get active {
    final index = _lastIndex;
    return _isVisible && index >= 0 ? _feedbacks[index] : null;
  }

  /// 1부터 세는 순번
  int get activeNumber => _lastIndex + 1;

  Feedback? get previous {
    final index = _isVisible ? _lastIndex - 1 : _lastIndex;
    return index < 0 ? null : _feedbacks[index];
  }

  Feedback? get next => _feedbacks.elementAtOrNull(_lastIndex + 1);

  static Duration _cueOf(Feedback feedback) =>
      feedback.timestamp > lead ? feedback.timestamp - lead : Duration.zero;

  /// [feedback]이 가리키는 장면부터 재생한다.
  void jumpTo(Feedback feedback) {
    _position = _cueOf(feedback);
    _show(feedback);
    _session.playFrom(_position);
    notifyListeners();
  }

  void _show(Feedback feedback) {
    _lastId = feedback.id;
    _shownAt = _position;
    _isVisible = true;
  }

  void _onTick() {
    final elapsed = _session.position - _position;
    if (elapsed == Duration.zero) return;
    _position = _session.position;
    final before = active;
    if (elapsed.isNegative ||
        elapsed > _jump ||
        (_lastId != null && _lastIndex < 0)) {
      _syncTo(_position);
    } else {
      _advance();
    }
    if (active != before) notifyListeners();
  }

  void _advance() {
    if (_isVisible && _position - _shownAt < _minimumStay) return;
    if (next case final next? when _cueOf(next) <= _position) {
      _show(next);
    } else if (active case final active?
        when _position >= active.timestamp + _linger) {
      _isVisible = false;
    }
  }

  /// 슬라이더 등으로 [position]으로 옮겨 왔을 때, 이미 지난 피드백은 건너뛴다.
  void _syncTo(Duration position) {
    final passed = _feedbacks.lastWhereOrNull((f) => _cueOf(f) <= position);
    if (passed == null) {
      _lastId = null;
      _isVisible = false;
      return;
    }
    // 같은 초에 여러 개가 있으면 첫 번째부터 차례로 보여준다
    _show(
      _feedbacks.firstWhere(
        (f) => f.timestamp.inSeconds == passed.timestamp.inSeconds,
      ),
    );
    _isVisible = position < passed.timestamp + _linger;
    if (!_isVisible) _lastId = passed.id;
  }

  @override
  void dispose() {
    _session.removeListener(_onTick);
    super.dispose();
  }
}
