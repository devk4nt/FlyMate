import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/app_constants.dart';
import '../../../core/extensions.dart';
import '../../design_system/design_system.dart';
import 'practice_mirror_bloc.dart';

/// 긴 세션도 그래프가 뭉개지지 않도록 구간 평균으로 줄인다.
List<double> downsample(List<double> samples, {int maxPoints = 240}) {
  final size = max(1, (samples.length / maxPoints).ceil());
  return [
    for (var start = 0; start < samples.length; start += size)
      () {
        final chunk = samples.sublist(start, min(start + size, samples.length));
        return chunk.reduce((a, b) => a + b) / chunk.length;
      }(),
  ];
}

class SmileReportChart extends StatelessWidget {
  const SmileReportChart({
    super.key,
    required this.samples,
    required this.duration,
    this.lineColor = Colors.greenAccent,
    this.labelColor = Colors.white60,
    this.gridColor = Colors.white24,
  });

  final List<double> samples;
  final Duration duration;
  final Color lineColor;
  final Color labelColor;
  final Color gridColor;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _ChartPainter(
      points: downsample(samples),
      duration: duration,
      lineColor: lineColor,
      labelColor: labelColor,
      gridColor: gridColor,
    ),
  );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.points,
    required this.duration,
    required this.lineColor,
    required this.labelColor,
    required this.gridColor,
  });

  static const _axisWidth = 34.0;
  static const _axisHeight = 16.0;

  final List<double> points;
  final Duration duration;
  final Color lineColor;
  final Color labelColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(
      0,
      6,
      size.width - _axisWidth,
      size.height - _axisHeight,
    );
    double y(double score) => plot.bottom - score.clamp(0, 1) * plot.height;

    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final value in const [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(0, y(value)), Offset(plot.right, y(value)), grid);
      _label(
        canvas,
        '${(value * 100).round()}%',
        Offset(plot.right + 4, y(value) - 6),
      );
    }
    _label(canvas, '0:00', Offset(0, plot.bottom + 3));
    final end = _text(duration.minuteSecond);
    end.paint(canvas, Offset(plot.right - end.width, plot.bottom + 3));

    if (points.isNotEmpty) {
      final step = points.length > 1 ? plot.width / (points.length - 1) : 0.0;
      final line = Path()..moveTo(0, y(points.first));
      for (var i = 1; i < points.length; i++) {
        line.lineTo(step * i, y(points[i]));
      }
      final area = Path.from(line)
        ..lineTo(step * (points.length - 1), plot.bottom)
        ..lineTo(0, plot.bottom)
        ..close();
      canvas
        ..drawPath(area, Paint()..color = lineColor.withValues(alpha: 0.18))
        ..drawPath(
          line,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeJoin = StrokeJoin.round,
        );
    }

    final threshold = y(PracticeMirrorConstants.smileThreshold);
    final rule = Paint()
      ..color = labelColor
      ..strokeWidth = 1;
    for (var x = 0.0; x < plot.right; x += 8) {
      canvas.drawLine(
        Offset(x, threshold),
        Offset(min(x + 4, plot.right), threshold),
        rule,
      );
    }
    final label = _text('미소 기준');
    label.paint(canvas, Offset(plot.right - label.width, threshold - 14));
  }

  TextPainter _text(String text) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: FMTypography.fontFamily,
        fontSize: 10,
        color: labelColor,
      ),
    ),
    textDirection: ui.TextDirection.ltr,
  )..layout();

  void _label(Canvas canvas, String text, Offset offset) =>
      _text(text).paint(canvas, offset);

  @override
  bool shouldRepaint(_ChartPainter oldDelegate) =>
      points != oldDelegate.points || lineColor != oldDelegate.lineColor;
}

/// 공유할 이미지를 미리 보여주고 내보낸다. 공유했으면 true로 닫힌다.
class SmileShareSheet extends StatefulWidget {
  const SmileShareSheet({super.key, required this.report});

  final PracticeMirrorState report;

  @override
  State<SmileShareSheet> createState() => _SmileShareSheetState();
}

class _SmileShareSheetState extends State<SmileShareSheet> {
  final _card = GlobalKey();
  var _isSharing = false;

  Future<void> _share(BuildContext buttonContext) async {
    setState(() => _isSharing = true);
    // iPad는 공유 창이 가리킬 위치가 필요하다
    final box = buttonContext.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    try {
      final boundary =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // 540×675pt × 2 = 1080×1350px (인스타 피드 4:5)
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final directory = await getTemporaryDirectory();
      final file = await File('${directory.path}/flymate-smile-report.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          title: 'FlyMate 미소 리포트',
          sharePositionOrigin: origin,
        ),
      );
      if (mounted && result.status != ShareResultStatus.dismissed) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        showToast(context, '이미지를 공유하지 못했어요.', type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      FMSpacing.lg,
      0,
      FMSpacing.lg,
      FMSpacing.lg,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FittedBox(
            child: RepaintBoundary(
              key: _card,
              child: SmileReportShareCard(report: widget.report),
            ),
          ),
        ),
        const SizedBox(height: FMSpacing.md),
        Builder(
          builder: (buttonContext) => FMButton(
            title: '이미지 공유하기',
            icon: Icons.ios_share,
            isLoading: _isSharing,
            onPressed: () => _share(buttonContext),
          ),
        ),
      ],
    ),
  );
}

/// 공유용 카드. 이미지로 내보내므로 글자 크기 설정과 다크 모드를 따르지 않는다.
class SmileReportShareCard extends StatelessWidget {
  const SmileReportShareCard({super.key, required this.report});

  static const _coralDeep = Color(0xFFDE4D73);

  final PracticeMirrorState report;

  static TextStyle _style(double size, FontWeight weight, [double alpha = 1]) =>
      TextStyle(
        fontFamily: FMTypography.fontFamily,
        fontSize: size,
        fontWeight: weight,
        color: FMColors.navy.withValues(alpha: alpha),
      );

  @override
  Widget build(BuildContext context) => MediaQuery.withNoTextScaling(
    child: Container(
      width: 540,
      height: 675,
      padding: const EdgeInsets.all(36),
      decoration: BoxDecoration(
        color: Colors.white,
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            Color.alphaBlend(
              FMColors.coral.withValues(alpha: 0.12),
              Colors.white,
            ),
            Colors.white,
            Color.alphaBlend(
              FMColors.sky.withValues(alpha: 0.10),
              Colors.white,
            ),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const FMAppIcon(size: 48),
              const SizedBox(width: 12),
              Text('FlyMate', style: _style(24, FontWeight.w700)),
              const Spacer(),
              Text(
                DateFormat('yyyy. M. d.')
                    .format(report.startedAt ?? DateTime.now()),
                style: _style(16, FontWeight.w500, 0.5),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('오늘의 미소 연습 완료 ✨', style: _style(24, FontWeight.w600)),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${(report.smileRatio * 100).floor()}%',
                style: _style(80, FontWeight.w700).copyWith(color: _coralDeep),
              ),
              const SizedBox(width: 10),
              Text('미소 유지율', style: _style(20, FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: FMColors.coral.withValues(alpha: 0.2),
                ),
              ),
              child: SmileReportChart(
                samples: report.samples,
                duration: report.measuredDuration,
                lineColor: _coralDeep,
                labelColor: FMColors.navy.withValues(alpha: 0.5),
                gridColor: FMColors.navy.withValues(alpha: 0.08),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              for (final (title, value) in [
                ('측정 시간', report.measuredDuration.minuteSecond),
                ('평균 미소 강도', '${(report.averageScore * 100).floor()}%'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: _style(14, FontWeight.w500, 0.5)),
                      Text(value, style: _style(24, FontWeight.w700)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              QrImageView(
                data: Platform.isAndroid
                    ? ServiceUrls.playStore
                    : ServiceUrls.appStore,
                size: 64,
                padding: EdgeInsets.zero,
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FlyMate에서 미소 연습을 시작해보세요 ✈️',
                    style: _style(15, FontWeight.w600),
                  ),
                  Text(
                    'QR을 스캔하면 ${Platform.isAndroid ? 'Google Play' : 'App Store'}로 이동해요',
                    style: _style(13, FontWeight.w400, 0.6),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
