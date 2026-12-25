import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// 재생한 영상을 기기에 캐시해 같은 영상의 재다운로드를 막는다.
///
/// 플레이어는 progressive MP4를 디스크에 캐시하지 않아, 같은 영상을 두 번 보면 두 번 모두
/// 서버에서 내려받는다. Supabase Cached Egress가 전송 바이트로 과금되어 실제 장애로 이어진 적이
/// 있으므로(docs/incidents/2026-10-16-cached-egress-outage.md) 첫 재생만 네트워크를 쓴다.
class VideoCache {
  VideoCache({
    http.Client? client,
    Future<Directory> Function()? directory,
    DateTime Function()? now,
  }) : _client = client ?? http.Client(),
       _directory = directory ?? _defaultDirectory,
       _now = now ?? DateTime.now;

  final http.Client _client;
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;

  /// 같은 영상을 동시에 요청하면 다운로드 하나를 공유한다.
  final _inFlight = <String, Future<Uri>>{};

  static const defaultTtl = Duration(days: 7);

  static Future<Directory> _defaultDirectory() async =>
      Directory('${(await getTemporaryDirectory()).path}/VideoCache');

  /// 서명 URL은 재발급마다 토큰이 바뀌므로 쿼리를 제외한 스토리지 경로를 키로 쓴다.
  static String cacheKey(Uri remote) =>
      remote.pathSegments.where((s) => s.isNotEmpty).join('_');

  /// 캐시에 있으면 로컬 파일 URI를, 없으면 내려받아 저장한 뒤 그 URI를 반환한다.
  /// 다운로드에 실패하면 원본을 돌려줘 스트리밍 재생으로 폴백한다.
  Future<Uri> localUri(Uri remote) {
    if (remote.isScheme('file') || remote.isScheme('asset')) {
      return Future.value(remote);
    }
    final key = cacheKey(remote);
    return _inFlight[key] ??= _resolve(remote, key).whenComplete(() {
      // remove가 돌려주는 Future는 자기 자신이라, 반환하면 영원히 끝나지 않는다
      unawaited(_inFlight.remove(key));
    });
  }

  Future<Uri> _resolve(Uri remote, String key) async {
    try {
      final dir = await _directory();
      final file = File('${dir.path}/$key');
      if (await file.exists()) {
        // TTL 정리가 LRU처럼 동작하도록 접근 시각을 갱신한다
        await file.setLastModified(_now());
        return file.uri;
      }
      await dir.create(recursive: true);
      final response = await _client.send(http.Request('GET', remote));
      if (response.statusCode != 200) {
        await response.stream.drain<void>();
        return remote;
      }
      // 중간에 끊긴 파일이 캐시로 남지 않도록 임시 파일에 받은 뒤 이름을 바꾼다
      final partial = File('${file.path}.part');
      await response.stream.pipe(partial.openWrite());
      await partial.rename(file.path);
      return file.uri;
    } catch (e) {
      debugPrint('영상 캐시 실패 — 스트리밍으로 폴백: $e');
      return remote;
    }
  }

  /// [ttl]보다 오래 재생하지 않은 파일을 지운다.
  Future<void> purgeStale({Duration ttl = defaultTtl}) async {
    try {
      final dir = await _directory();
      if (!await dir.exists()) return;
      final cutoff = _now().subtract(ttl);
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        if ((await entity.lastModified()).isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } catch (e) {
      debugPrint('영상 캐시 정리 실패: $e');
    }
  }
}
