import 'dart:convert';

import 'package:alrahaf/doctor_profile.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

class InstagramStoryViewer extends StatefulWidget {
  final List<String> mediaUrls;
  final Map<String, dynamic> doctor;
  final List<Map<String, dynamic>> dailys;
  final Function(String) onLike;
  final Map<String, bool> userLikes;
  final Map<String, int> likesCount;

  const InstagramStoryViewer({
    super.key,
    required this.mediaUrls,
    required this.doctor,
    required this.dailys,
    required this.onLike,
    required this.userLikes,
    required this.likesCount,
  });

  @override
  State<InstagramStoryViewer> createState() => InstagramStoryViewerState();
}

class InstagramStoryViewerState extends State<InstagramStoryViewer>
    with SingleTickerProviderStateMixin {
  late PageController _pageController;
  late AnimationController _animationController;
  int _currentIndex = 0;
  List<double> _progress = [];
  bool _isPaused = false;
  final Map<int, double> _videoDurations = {};
  final Map<int, VideoPlayerController> _videoControllers = {};
  final Map<int, bool> _videosInitialized = {};

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    );

    _progress = List.generate(widget.mediaUrls.length, (index) => 0.0);
    _initializeCurrentMedia();

    _animationController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _nextStory();
      }
    });
  }

  void _initializeCurrentMedia() async {
    final mediaUrl = widget.mediaUrls[_currentIndex];
    final isVideo =
        mediaUrl.toLowerCase().endsWith('.mp4') ||
        mediaUrl.toLowerCase().endsWith('.mov');

    if (isVideo && !_videosInitialized.containsKey(_currentIndex)) {
      try {
        final controller = VideoPlayerController.networkUrl(
          Uri.parse(mediaUrl),
        );
        _videoControllers[_currentIndex] = controller;
        _videosInitialized[_currentIndex] = false;

        await controller.initialize();

        if (mounted) {
          final duration = controller.value.duration;
          _videoDurations[_currentIndex] = duration.inMilliseconds.toDouble();

          _animationController.duration = duration;
          _videosInitialized[_currentIndex] = true;

          if (!_isPaused) {
            controller.play();
            _animationController.forward();
          }
        }
      } catch (e) {
        debugPrint('Error initializing video: $e');
        _videoDurations[_currentIndex] = 5000;
        _videosInitialized[_currentIndex] = true;
        _animationController.duration = const Duration(seconds: 5);
        if (!_isPaused) {
          _animationController.forward();
        }
      }
    } else if (!isVideo) {
      _animationController.duration = const Duration(seconds: 5);
      if (!_isPaused) {
        _animationController.forward();
      }
    } else if (isVideo && _videosInitialized[_currentIndex] == true) {
      final controller = _videoControllers[_currentIndex];
      if (controller != null && !_isPaused) {
        controller.play();
        _animationController.forward();
      }
    }
  }

  void _nextStory() {
    if (_currentIndex < widget.mediaUrls.length - 1) {
      _pauseCurrentMedia();

      setState(() {
        _progress[_currentIndex] = 1.0;
        _currentIndex++;
        _animationController.reset();
      });

      _initializeCurrentMedia();
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    } else {
      Navigator.pop(context);
    }
  }

  void _previousStory() {
    if (_currentIndex > 0) {
      _pauseCurrentMedia();

      setState(() {
        _progress[_currentIndex] = 0.0;
        _currentIndex--;
        _animationController.reset();
      });

      _initializeCurrentMedia();
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _pauseCurrentMedia() {
    _animationController.stop();
    final controller = _videoControllers[_currentIndex];
    if (controller != null && controller.value.isPlaying) {
      controller.pause();
    }
  }

  void _playCurrentMedia() {
    if (!_isPaused) {
      _animationController.forward();
      final controller = _videoControllers[_currentIndex];
      if (controller != null && !controller.value.isPlaying) {
        controller.play();
      }
    }
  }

  void _togglePause() {
    setState(() {
      _isPaused = !_isPaused;
      if (_isPaused) {
        _pauseCurrentMedia();
      } else {
        _playCurrentMedia();
      }
    });
  }

  void _updateProgress() {
    if (!_isPaused) {
      setState(() {
        _progress[_currentIndex] = _animationController.value;
      });
    }
  }

  @override
  void dispose() {
    for (final controller in _videoControllers.values) {
      controller.dispose();
    }
    _videoControllers.clear();
    _videosInitialized.clear();

    _pageController.dispose();
    _animationController.dispose();
    super.dispose();
  }

  String _getStoryTimeAgo(String? dateString) {
    if (dateString == null) return 'الآن';
    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);
      if (difference.inMinutes < 60) {
        return 'قبل ${difference.inMinutes} د';
      } else if (difference.inHours < 24) {
        return 'قبل ${difference.inHours} س';
      } else {
        return 'قبل ${difference.inDays} ي';
      }
    } catch (e) {
      return 'الآن';
    }
  }

  @override
  Widget build(BuildContext context) {
    _animationController.removeListener(_updateProgress);
    _animationController.addListener(_updateProgress);

    final currentDaily = widget.dailys.isNotEmpty
        ? widget.dailys[_currentIndex % widget.dailys.length]
        : {};
    final contentId = currentDaily['id']?.toString() ?? '';

    return Stack(
      children: [
        GestureDetector(
          onTapDown: (details) {
            final screenWidth = MediaQuery.of(context).size.width;
            if (details.localPosition.dx < screenWidth / 3) {
              _previousStory();
            } else if (details.localPosition.dx > screenWidth * 2 / 3) {
              _nextStory();
            } else {
              _togglePause();
            }
          },
          child: PageView.builder(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: widget.mediaUrls.length,
            onPageChanged: (index) {
              _pauseCurrentMedia();

              setState(() {
                _currentIndex = index;
                _animationController.reset();
              });
              _initializeCurrentMedia();
            },
            itemBuilder: (context, index) {
              final mediaUrl = widget.mediaUrls[index];
              final isVideo =
                  mediaUrl.toLowerCase().endsWith('.mp4') ||
                  mediaUrl.toLowerCase().endsWith('.mov');
              final isCurrent = index == _currentIndex;

              return Container(
                color: Colors.black,
                child: isVideo
                    ? _StoryVideoPlayer(
                        videoUrl: mediaUrl,
                        isPaused: _isPaused || !isCurrent,
                        controller: _videoControllers[index],
                        isInitialized: _videosInitialized[index] ?? false,
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          return Center(
                            child: SizedBox(
                              height: double.infinity,
                              child: CachedNetworkImage(
                                imageUrl: mediaUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Container(
                                  color: Colors.grey[900],
                                  child: const Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                                errorWidget: (context, url, error) =>
                                    const Icon(
                                      Icons.error,
                                      color: Colors.white,
                                    ),
                              ),
                            ),
                          );
                        },
                      ),
              );
            },
          ),
        ),

        Positioned(
          left: 0,
          right: 0,
          child: Container(
            height: 180,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.black87, const Color(0x00000000)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ),

        Positioned(
          top: 80,
          left: 16,
          right: 16,
          child: Row(
            children: [
              ..._progress.asMap().entries.map((entry) {
                final progress = entry.value;
                return Expanded(
                  child: Container(
                    height: 3,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white24,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 100),
                          width:
                              progress *
                              (MediaQuery.of(context).size.width - 32) /
                              widget.mediaUrls.length,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),

        Positioned(
          top: 100,
          right: 20,
          child: GestureDetector(
            onTap: () async {
              int? doctorId =
                  widget.doctor['id'] ?? widget.doctor['doctors']?['id'];

              if (doctorId == null) {
                final doctorName = widget.doctor['name'];
                if (doctorName != null && doctorName.isNotEmpty) {
                  try {
                    final response = await Supabase.instance.client
                        .from('doctors')
                        .select('id')
                        .eq('name', doctorName)
                        .maybeSingle();

                    if (response != null && response['id'] != null) {
                      doctorId = response['id'];
                    }
                  } catch (e) {
                    debugPrint('❌ Error fetching doctor by name: $e');
                  }
                }
              }

              if (doctorId == null) {
                return;
              }
              _isPaused = true;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => DoctorProfile(doctorId: doctorId!),
                ),
              );
            },
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundImage: widget.doctor['image_url'] != null
                      ? NetworkImage(widget.doctor['image_url'])
                      : null,
                  child: widget.doctor['image_url'] == null
                      ? const Icon(Icons.person, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.doctor['name'] ?? 'غير معروف',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      _getStoryTimeAgo(currentDaily['created_at']),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),

        Positioned(
          bottom: 120,
          right: 20,
          child: Column(
            children: [
              IconButton(
                icon: Icon(
                  widget.userLikes[contentId] ?? false
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: Colors.white,
                  size: 30,
                ),
                onPressed: () {
                  debugPrint('Like button pressed for content: $contentId');
                  widget.onLike(contentId);
                },
              ),
              Text(
                '${widget.likesCount[contentId] ?? 0}',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),

        Positioned(
          top: 100,
          left: 20,
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey[800]!.withOpacity(0.5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.close, color: Colors.white),
            ),
          ),
        ),

        if (_isPaused)
          Positioned(
            top: MediaQuery.of(context).size.height / 2 - 30,
            left: MediaQuery.of(context).size.width / 2 - 30,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Colors.black54,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow,
                color: Colors.white,
                size: 40,
              ),
            ),
          ),
      ],
    );
  }
}

class VideoThumbnailWidget extends StatefulWidget {
  final String videoUrl;
  final double borderRadius;

  const VideoThumbnailWidget({
    super.key,
    required this.videoUrl,
    this.borderRadius = 25,
  });

  @override
  State<VideoThumbnailWidget> createState() => _VideoThumbnailWidgetState();
}

class _VideoThumbnailWidgetState extends State<VideoThumbnailWidget> {
  String? _thumbnailPath;

  @override
  void initState() {
    super.initState();
    _generateThumbnail();
  }

  Future<void> _generateThumbnail() async {
    try {
      final thumb = await VideoThumbnail.thumbnailData(
        video: widget.videoUrl,
        imageFormat: ImageFormat.JPEG,
        maxHeight: 400,
        quality: 75,
      );

      if (mounted) {
        setState(() {
          _thumbnailPath = thumb != null ? base64Encode(thumb) : null;
        });
      }
    } catch (e) {
      debugPrint("❌ Thumbnail error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: _thumbnailPath == null
          ? Container(
              color: Colors.grey[300],
              child: const Center(child: CircularProgressIndicator()),
            )
          : Image.memory(
              base64Decode(_thumbnailPath!),
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
            ),
    );
  }
}

class _StoryVideoPlayer extends StatefulWidget {
  final String videoUrl;
  final bool isPaused;
  final VideoPlayerController? controller;
  final bool isInitialized;

  const _StoryVideoPlayer({
    required this.videoUrl,
    required this.isPaused,
    this.controller,
    required this.isInitialized,
  });

  @override
  State<_StoryVideoPlayer> createState() => _StoryVideoPlayerState();
}

class _StoryVideoPlayerState extends State<_StoryVideoPlayer> {
  late VideoPlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        widget.controller ??
        VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
  }

  @override
  void didUpdateWidget(_StoryVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isPaused != oldWidget.isPaused) {
      if (widget.isPaused) {
        _controller.pause();
      } else {
        _controller.play();
      }
    }
  }

  @override
  void dispose() {
    if (widget.controller == null) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isInitialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(0),
      child: FittedBox(
        fit: BoxFit.cover, // 👈 هذا هو اللي يخلي الفيديو يملأ المساحة
        alignment: Alignment.center,
        child: SizedBox(
          width: _controller.value.size.width,
          height: _controller.value.size.height,
          child: VideoPlayer(_controller),
        ),
      ),
    );
  }
}
