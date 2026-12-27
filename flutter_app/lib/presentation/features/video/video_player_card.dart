import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart' hide Feedback;
import 'package:video_player/video_player.dart';

import '../../../core/extensions.dart';
import '../../../core/video_cache.dart';
import '../../../domain/entities/feedback.dart';
import '../../common/secure_screen.dart';
import '../../design_system/design_system.dart';
import 'video_session.dart';

/// 스크롤 화면 안에 놓는 16:9 플레이어 (빠른 피드백 작성·상세)
class VideoPlayerCard extends StatefulWidget {
  const VideoPlayerCard({super.key, required this.url, this.autoplay = false});

  final Uri url;
  final bool autoplay;

  @override
  State<VideoPlayerCard> createState() => _VideoPlayerCardState();
}

class _VideoPlayerCardState extends State<VideoPlayerCard> {
  late final _session = VideoSession(
    url: widget.url,
    cache: context.read<VideoCache>(),
  );

  @override
  void initState() {
    super.initState();
    if (widget.autoplay) _session.play();
  }

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SecureScreen(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(FMRadius.md),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: ColoredBox(
          color: Colors.black,
          child: ListenableBuilder(
            listenable: _session,
            builder: (context, _) => _player(),
          ),
        ),
      ),
    ),
  );

  Widget _player() {
    final controller = _session.controller;
    if (_session.hasError) {
      return Center(
        child: TextButton.icon(
          onPressed: _session.load,
          icon: const Icon(Icons.refresh),
          label: const Text('영상 다시 불러오기'),
        ),
      );
    }
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          button: true,
          label: _session.isPlaying ? '일시정지' : '재생',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _session.togglePlay,
            child: Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
            ),
          ),
        ),
        if (!_session.isPlaying)
          const IgnorePointer(
            child: Center(
              child: Icon(Icons.play_arrow, size: 56, color: Colors.white),
            ),
          ),
        Positioned(
          left: FMSpacing.sm,
          right: FMSpacing.sm,
          bottom: 0,
          child: VideoSeekBar(session: _session),
        ),
      ],
    );
  }
}

/// 재생 위치 슬라이더와 시간 표시. [feedbacks]의 시점을 점으로 찍는다.
class VideoSeekBar extends StatelessWidget {
  const VideoSeekBar({
    super.key,
    required this.session,
    this.feedbacks = const [],
  });

  final VideoSession session;
  final List<Feedback> feedbacks;

  @override
  Widget build(BuildContext context) {
    final total = session.duration.inMilliseconds;
    final position = session.position.inMilliseconds.clamp(0, total);
    final style = FMTypography.caption2.copyWith(
      color: Colors.white,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        ExcludeSemantics(
          child: Text(session.position.minuteSecond, style: style),
        ),
        Expanded(
          child: Semantics(
            label: '재생 위치',
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                trackShape: _MarkedTrackShape([
                  if (total > 0)
                    for (final f in feedbacks)
                      (
                        at: (f.timestamp.inMilliseconds / total).clamp(0, 1),
                        isDone: f.isAcknowledged,
                      ),
                ]),
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: Colors.white,
                thumbColor: Colors.white,
                inactiveTrackColor: Colors.white30,
              ),
              child: Slider(
                value: position.toDouble(),
                max: total > 0 ? total.toDouble() : 1,
                semanticFormatterCallback: (value) =>
                    '${Duration(milliseconds: value.round()).minuteSecond} / ${session.duration.minuteSecond}',
                onChanged: total > 0
                    ? (value) =>
                          session.seekTo(Duration(milliseconds: value.round()))
                    : null,
              ),
            ),
          ),
        ),
        ExcludeSemantics(
          child: Text(session.duration.minuteSecond, style: style),
        ),
      ],
    );
  }
}

/// 피드백 시점을 트랙 위에 찍는다. 아직 확인하지 않은 것은 크고 밝게 표시한다.
class _MarkedTrackShape extends RoundedRectSliderTrackShape {
  const _MarkedTrackShape(this.markers);

  final List<({double at, bool isDone})> markers;

  static const _outline = 2.0;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    super.paint(
      context,
      offset,
      parentBox: parentBox,
      sliderTheme: sliderTheme,
      enableAnimation: enableAnimation,
      textDirection: textDirection,
      thumbCenter: thumbCenter,
      secondaryOffset: secondaryOffset,
      isDiscrete: isDiscrete,
      isEnabled: isEnabled,
      additionalActiveTrackHeight: additionalActiveTrackHeight,
    );
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    // 확인하지 않은 점이 겹친 점 위로 오도록 나중에 그린다
    for (final isDone in [true, false]) {
      for (final marker in markers.where((m) => m.isDone == isDone)) {
        final center = Offset(
          track.left + track.width * marker.at,
          track.center.dy,
        );
        final radius = isDone ? 3.0 : 4.5;
        context.canvas
          ..drawCircle(center, radius + _outline, Paint()..color = Colors.black)
          ..drawCircle(
            center,
            radius,
            Paint()..color = isDone ? Colors.white60 : Colors.white,
          );
      }
    }
  }
}
