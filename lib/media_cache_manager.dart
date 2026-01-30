import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:video_player/video_player.dart';

class MediaCacheManager {
  static final DefaultCacheManager imageCacheManager = DefaultCacheManager();
  static final Map<String, VideoPlayerController> videoCache = {};

  // تحميل الصورة مع الكاش
  static Future<String> getCachedImageUrl(String url) async {
    final file = await imageCacheManager.getSingleFile(url);
    return file.path;
  }

  // تحميل الفيديو مع الكاش
  static Future<VideoPlayerController> getCachedVideoController(
    String url,
  ) async {
    // إذا الفيديو موجود في الكاش، نرجعه
    if (videoCache.containsKey(url)) {
      return videoCache[url]!;
    }

    // إذا لا، نحمل الفيديو ونخزنه في الكاش
    final file = await imageCacheManager.getSingleFile(url);
    final controller = VideoPlayerController.file(file);
    await controller.initialize();
    controller.setLooping(true);

    videoCache[url] = controller;
    return controller;
  }

  // تنظيف الكاش
  static void clearCache() {
    for (final controller in videoCache.values) {
      controller.dispose();
    }
    videoCache.clear();
    imageCacheManager.emptyCache();
  }

  // تنظيف الفيديوهات فقط
  static void clearVideoCache() {
    for (final controller in videoCache.values) {
      controller.dispose();
    }
    videoCache.clear();
  }
}
