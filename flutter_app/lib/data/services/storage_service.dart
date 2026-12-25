import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/app_constants.dart';

/// 스토리지 경로 규칙.
///
/// iOS 네이티브 앱은 Swift의 `UUID` 문자열화 규칙에 따라 **대문자** UUID로 경로를 만들었다.
/// 스토리지 키는 대소문자를 구분하므로, 같은 규칙을 지켜야 기존 영상을 재생할 수 있고
/// 아직 업데이트하지 않은 iOS 사용자도 새 앱에서 올린 영상을 볼 수 있다.
abstract final class StoragePaths {
  static String video(String studyId, String videoId) =>
      '${studyId.toUpperCase()}/${videoId.toUpperCase()}.mp4';

  static String thumbnail(String studyId, String videoId) =>
      '${studyId.toUpperCase()}/${videoId.toUpperCase()}.jpg';

  // 썸네일 업로드 정책이 두 번째 폴더를 `auth.uid()::text`(소문자)와 비교한다.
  static String quickVideo(String userId, String requestId) =>
      'quick/${userId.toLowerCase()}/${requestId.toUpperCase()}.mp4';

  static String quickThumbnail(String userId, String requestId) =>
      'quick/${userId.toLowerCase()}/${requestId.toUpperCase()}.jpg';

  static String profileImage(String userId) => '${userId.toUpperCase()}.jpg';
}

class StorageService {
  const StorageService(this._client);

  final SupabaseClient _client;

  StorageFileApi get _videos => _client.storage.from('videos');
  StorageFileApi get _thumbnails => _client.storage.from('thumbnails');
  StorageFileApi get _profileImages => _client.storage.from('profile-images');

  Future<void> uploadVideo(String path, File file) => _videos.upload(
    path,
    file,
    fileOptions: const FileOptions(contentType: 'video/mp4'),
  );

  /// 썸네일을 업로드하고 공개 URL을 반환한다.
  Future<String> uploadThumbnail(String path, Uint8List data) async {
    await _thumbnails.uploadBinary(
      path,
      data,
      fileOptions: const FileOptions(contentType: 'image/jpeg'),
    );
    return _thumbnails.getPublicUrl(path);
  }

  Future<Uri> signedVideoUrl(String path) async => Uri.parse(
    await _videos.createSignedUrl(
      path,
      AppConstants.signedVideoUrlExpirySeconds,
    ),
  );

  /// 서명 URL을 일괄 발급한다. 발급에 실패한 경로는 결과에서 빠진다.
  Future<Map<String, Uri>> signedVideoUrls(List<String> paths) async {
    if (paths.isEmpty) return const {};
    final results = await _videos.createSignedUrlsResult(
      paths,
      AppConstants.signedVideoUrlExpirySeconds,
    );
    final urls = <String, Uri>{};
    for (final result in results) {
      switch (result) {
        case SignedUrlSuccess(:final path, :final signedUrl):
          urls[path] = Uri.parse(signedUrl);
        case SignedUrlFailure(:final path, :final error):
          debugPrint('영상 서명 URL 발급 실패 — $path: $error');
      }
    }
    return urls;
  }

  /// 파일 정리 실패가 본 흐름을 막지 않도록 best-effort로 삭제한다.
  Future<void> removeFiles({
    List<String> videos = const [],
    List<String> thumbnails = const [],
  }) async {
    try {
      if (videos.isNotEmpty) await _videos.remove(videos);
      if (thumbnails.isNotEmpty) await _thumbnails.remove(thumbnails);
    } catch (e) {
      debugPrint('스토리지 파일 정리 실패: $e');
    }
  }

  Future<void> removeStudyVideos(String studyId, List<String> videoIds) =>
      removeFiles(
        videos: [for (final id in videoIds) StoragePaths.video(studyId, id)],
        thumbnails: [
          for (final id in videoIds) StoragePaths.thumbnail(studyId, id),
        ],
      );

  /// 같은 경로에 덮어쓰므로 버전 쿼리를 붙여 CDN·이미지 캐시를 무효화한다.
  Future<String> uploadProfileImage(String userId, Uint8List data) async {
    final path = StoragePaths.profileImage(userId);
    await _profileImages.uploadBinary(
      path,
      data,
      fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
    );
    final version = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return '${_profileImages.getPublicUrl(path)}?v=$version';
  }
}
