import 'dart:io';
import 'dart:typed_data';

import 'package:video_compress/video_compress.dart';

import '../../core/app_error.dart';
import '../../core/extensions.dart';
import '../../domain/repositories/repositories.dart';

/// 업로드 전에 영상을 자르고 압축하고 썸네일을 만든다.
class VideoProcessor {
  const VideoProcessor();

  Future<Duration> durationOf(String path) async {
    final info = await VideoCompress.getMediaInfo(path);
    return Duration(milliseconds: (info.duration ?? 0).round());
  }

  /// [start]부터 최대 [maximumDuration]까지를 MP4로 압축한다.
  Future<VideoFile> process(
    String path, {
    required Duration start,
    required Duration maximumDuration,
  }) async {
    final total = await durationOf(path);
    final needsTrim = total > maximumDuration;
    final info = await VideoCompress.compressVideo(
      path,
      quality: VideoQuality.MediumQuality,
      includeAudio: true,
      startTime: needsTrim ? start.inSeconds : null,
      duration: needsTrim
          ? trimArgument(
              total: total,
              start: start,
              length: maximumDuration,
              isAndroid: Platform.isAndroid,
            )
          : null,
    );
    final file = info?.file;
    if (file == null) {
      throw const BusinessError(BusinessErrorType.invalidVideoFormat);
    }
    return VideoFile(
      file: file,
      duration: await durationOf(file.path),
      thumbnail: await _thumbnail(file.path),
    );
  }

  /// video_compress의 `duration` 인자는 플랫폼마다 뜻이 다르다.
  /// iOS는 잘라낼 길이, Android는 **끝에서 버릴 길이**(TrimDataSource의 trimEnd)로 해석한다.
  static int trimArgument({
    required Duration total,
    required Duration start,
    required Duration length,
    required bool isAndroid,
  }) {
    if (!isAndroid) return length.inSeconds;
    final tail = (total.seconds - start.inSeconds - length.inSeconds).ceil();
    return tail < 0 ? 0 : tail;
  }

  Future<Uint8List?> _thumbnail(String path) async {
    try {
      return await VideoCompress.getByteThumbnail(path, quality: 70);
    } catch (_) {
      return null; // 썸네일은 없어도 업로드할 수 있다
    }
  }
}
