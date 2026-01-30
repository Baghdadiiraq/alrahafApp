import 'package:alrahaf/media_cache_manager.dart';
import 'package:alrahaf/myColors.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

class ArticleMediaViewer extends StatefulWidget {
  final List<String> mediaUrls;

  const ArticleMediaViewer({super.key, required this.mediaUrls});

  @override
  State<ArticleMediaViewer> createState() => ArticleMediaViewerState();
}

class ArticleMediaViewerState extends State<ArticleMediaViewer>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  late PageController _pageController;
  int _currentIndex = 0;
  final Map<int, VideoPlayerController> _videoControllers = {};
  final Map<int, bool> _videoInitialized = {};

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _initializeMedia(0);
  }

  @override
  void dispose() {
    _pauseAllVideos();
    for (final controller in _videoControllers.values) {
      controller.dispose();
    }
    _videoControllers.clear();

    _pageController.dispose();
    super.dispose();
  }

  void _initializeMedia(int index) async {
    final mediaUrl = widget.mediaUrls[index];
    final isVideo =
        mediaUrl.toLowerCase().endsWith('.mp4') ||
        mediaUrl.toLowerCase().endsWith('.mov');

    if (isVideo && !_videoControllers.containsKey(index)) {
      try {
        final controller = await MediaCacheManager.getCachedVideoController(
          mediaUrl,
        );

        _videoControllers[index] = controller;
        _videoInitialized[index] = false;

        controller.initialize().then((_) {
          if (mounted) {
            setState(() {
              _videoInitialized[index] = true;
            });
            if (index == _currentIndex) {
              controller.play();
            }
          }
        });
      } catch (e) {
        debugPrint('Error caching video: $e');
        _initializeVideoFromNetwork(index, mediaUrl);
      }
    }
  }

  void _initializeVideoFromNetwork(int index, String mediaUrl) {
    final controller = VideoPlayerController.networkUrl(Uri.parse(mediaUrl));

    _videoControllers[index] = controller;
    _videoInitialized[index] = false;

    controller.initialize().then((_) {
      if (mounted) {
        setState(() {
          _videoInitialized[index] = true;
        });
        if (index == _currentIndex) {
          controller.play();
          controller.setLooping(true);
        }
      }
    });
  }

  void _playCurrentVideo() {
    final controller = _videoControllers[_currentIndex];
    if (controller != null && _videoInitialized[_currentIndex] == true) {
      controller.play();
    }
  }

  void _pauseAllVideos() {
    for (final controller in _videoControllers.values) {
      if (controller.value.isPlaying) {
        controller.pause();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Stack(
      children: [
        PageView.builder(
          controller: _pageController,
          itemCount: widget.mediaUrls.length,
          onPageChanged: (index) {
            setState(() {
              _pauseAllVideos();
              _currentIndex = index;
            });
            _initializeMedia(index);
            _playCurrentVideo();
          },
          itemBuilder: (context, index) {
            final mediaUrl = widget.mediaUrls[index];
            final isVideo =
                mediaUrl.toLowerCase().endsWith('.mp4') ||
                mediaUrl.toLowerCase().endsWith('.mov');

            return GestureDetector(
              onTap: () {
                if (isVideo && _videoInitialized[index] == true) {
                  final controller = _videoControllers[index]!;
                  if (controller.value.isPlaying) {
                    controller.pause();
                  } else {
                    controller.play();
                  }
                  setState(() {});
                }
              },
              child: Container(
                decoration: BoxDecoration(gradient: MyColors.gradientOne),
                child: isVideo
                    ? _buildVideoPlayer(index)
                    : CachedNetworkImage(
                        imageUrl: mediaUrl,
                        fit: BoxFit.cover,
                        cacheManager: MediaCacheManager.imageCacheManager,
                        cacheKey: mediaUrl,
                        maxWidthDiskCache: 1080,
                        maxHeightDiskCache: 1920,
                        placeholder: (context, url) => Container(
                          color: Colors.grey[300],
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                        errorWidget: (context, url, error) =>
                            const Icon(Icons.error),
                      ),
              ),
            );
          },
        ),

        if (widget.mediaUrls.length > 1)
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int i = 0; i < widget.mediaUrls.length; i++)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _currentIndex == i ? Colors.white : Colors.white54,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildVideoPlayer(int index) {
    final controller = _videoControllers[index];
    final isInitialized = _videoInitialized[index] == true;

    if (!isInitialized || controller == null) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: controller.value.aspectRatio,
      child: FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
