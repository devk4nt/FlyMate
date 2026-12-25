import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../core/extensions.dart';
import '../../../core/video_cache.dart';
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

/// 재생 위치 슬라이더와 시간 표시
class VideoSeekBar extends StatelessWidget {
  const VideoSeekBar({super.key, required this.session});

  final VideoSession session;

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
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                activeTrackColor: FMColors.sky,
                thumbColor: FMColors.sky,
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
