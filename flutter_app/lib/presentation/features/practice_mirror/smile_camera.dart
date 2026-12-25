import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:material_ui/material_ui.dart';

enum SmileCameraStatus { loading, running, permissionDenied, unavailable }

/// 전면 카메라 프레임을 기기 안에서 분석해 미소 확률을 내보낸다.
///
/// 프레임은 저장하거나 전송하지 않는다.
class SmileCamera extends ChangeNotifier with WidgetsBindingObserver {
  SmileCamera({required this._onAnalyzed}) {
    WidgetsBinding.instance.addObserver(this);
    unawaited(start());
  }

  /// 얼굴이 없으면 null
  final ValueChanged<double?> _onAnalyzed;

  final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableClassification: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.2,
    ),
  );

  CameraController? _controller;
  var _status = SmileCameraStatus.loading;
  var _isAnalyzing = false;
  var _isStarting = false;
  var _isDisposed = false;

  CameraController? get controller => _controller;
  SmileCameraStatus get status => _status;

  Future<void> start() async {
    if (_isStarting || _controller != null || _isDisposed) return;
    _isStarting = true;
    CameraController? controller;
    try {
      final cameras = await availableCameras();
      final front = cameras
          .where((c) => c.lensDirection == CameraLensDirection.front)
          .firstOrNull;
      if (front == null) return _update(SmileCameraStatus.unavailable);
      controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
        // ML Kit이 바로 읽을 수 있는 형식
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await controller.initialize();
      if (_isDisposed) return await controller.dispose();
      await controller.startImageStream(
        (image) => unawaited(_analyze(image, front.sensorOrientation)),
      );
      _controller = controller;
      _update(SmileCameraStatus.running);
    } on CameraException catch (e) {
      await controller?.dispose();
      _update(
        e.code.startsWith('CameraAccess')
            ? SmileCameraStatus.permissionDenied
            : SmileCameraStatus.unavailable,
      );
    } finally {
      _isStarting = false;
    }
  }

  void _update(SmileCameraStatus status) {
    if (_isDisposed) return;
    _status = status;
    notifyListeners();
  }

  Future<void> _analyze(CameraImage image, int sensorOrientation) async {
    // 분석이 밀리면 프레임을 버려 항상 최신 얼굴을 본다
    if (_isAnalyzing || _isDisposed) return;
    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    final format = InputImageFormatValue.fromRawValue(image.format.raw as int);
    if (rotation == null || format == null || image.planes.length != 1) return;
    _isAnalyzing = true;
    try {
      final faces = await _detector.processImage(
        InputImage.fromBytes(
          bytes: image.planes.single.bytes,
          metadata: InputImageMetadata(
            size: Size(image.width.toDouble(), image.height.toDouble()),
            rotation: rotation,
            format: format,
            bytesPerRow: image.planes.single.bytesPerRow,
          ),
        ),
      );
      if (!_isDisposed) _onAnalyzed(faces.firstOrNull?.smilingProbability);
    } catch (e) {
      debugPrint('얼굴 분석 실패: $e');
    } finally {
      _isAnalyzing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
        final controller = _controller;
        _controller = null;
        _update(SmileCameraStatus.loading);
        unawaited(controller?.dispose());
      case AppLifecycleState.resumed:
        // 설정에서 권한을 허용하고 돌아온 경우도 여기서 다시 시작한다
        unawaited(start());
      default:
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_controller?.dispose());
    unawaited(_detector.close());
    super.dispose();
  }
}

/// 화면을 가득 채우는 카메라 프리뷰
class SmileCameraPreview extends StatelessWidget {
  const SmileCameraPreview({
    super.key,
    required this.controller,
    required this.isMirrored,
  });

  final CameraController controller;
  final bool isMirrored;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.previewSize!;
    return Transform.flip(
      // 플러그인은 전면 프리뷰를 거울처럼 뒤집어 보여준다. 기본은 면접관 시점이라 되돌린다
      flipX: !isMirrored,
      child: ClipRect(
        child: OverflowBox(
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox.fromSize(
              // 센서는 가로로 누워 있어 세로 화면에서는 가로·세로가 바뀐다
              size: Size(size.height, size.width),
              child: CameraPreview(controller),
            ),
          ),
        ),
      ),
    );
  }
}
