// ignore_for_file: must_call_super, depend_on_referenced_packages

import 'dart:io';
import 'package:alrahaf/clinic_booking.dart';
import 'package:alrahaf/doctor_profile.dart';
import 'package:alrahaf/myColors.dart';
import 'package:alrahaf/onBoarding.dart';
import 'package:alrahaf/phone_call_booking.dart';
import 'package:alrahaf/skeleton_container.dart';
import 'package:alrahaf/story_viewer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

class HomePage extends StatefulWidget {
  final int? userId;
  final String? userToken;
  final VoidCallback? onConsultationTap;

  const HomePage({
    super.key,
    this.userId,
    this.userToken,
    this.onConsultationTap,
  });

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with AutomaticKeepAliveClientMixin<HomePage> {
  int _articlesPage = 0;
  final int _articlesPerPage = 3;
  bool _loadingMoreArticles = false;
  bool _hasMoreArticles = true;
  final ScrollController _scrollController = ScrollController();
  @override
  bool get wantKeepAlive => true; // 👈 يخلي الصفحة محفوظة بالذاكرة

  final supabase = Supabase.instance.client;

  List<Map<String, dynamic>> doctorsWithDailys = [];
  List<Map<String, dynamic>> articles = [];
  Map<String, int> likesCount = {};
  Map<String, bool> userLikes = {};
  Map<String, List<Map<String, dynamic>>> comments = {};
  List<Map<String, dynamic>> advertisements = [];
  final Map<int, VideoPlayerController> _videoControllers = {};
  final Map<int, bool> _videoInitialized = {};
  String? userToken;
  bool loading = true;
  int? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserIdAndFetch();

    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        _loadMoreArticles();
      }
    });
  }

  Future<void> _loadMoreArticles() async {
    if (!_loadingMoreArticles && _hasMoreArticles) {
      await _fetchArticles(loadMore: true);
    }
  }

  Future<void> _loadCurrentUserIdAndFetch() async {
    _currentUserId = widget.userId;
    userToken = widget.userToken;

    if (_currentUserId == null) {
      final prefs = await SharedPreferences.getInstance();
      final idStr = prefs.getString('user_token');
      if (idStr != null) {
        _currentUserId = int.tryParse(idStr);
      }
    }

    debugPrint('Current User ID: $_currentUserId');
    await fetchData();
  }

  Future<void> fetchData() async {
    try {
      setState(() {
        loading = true;
        // إعادة تعيين حالة الفيديوهات
        _videoControllers.clear();
        _videoInitialized.clear();
      });

      // جلب الإعلانات
      final adsResponse = await supabase
          .from('content')
          .select('id, media_urls, action')
          .eq('type', 'advertisement')
          .order('created_at', ascending: false);

      // جلب اليوميات النشطة
      final dailysResponse = await supabase
          .from('content')
          .select('*, doctors(id, name, image_url, specialization)')
          .eq('type', 'daily')
          .gt('expires_at', DateTime.now().toIso8601String())
          .order('created_at', ascending: false);

      // جلب المقالات - أول صفحة فقط
      await _fetchArticles(loadMore: false);

      // 🔹 جلب جميع الإعجابات للتأكد من تحديث likesCount
      final likesResponse = await supabase
          .from('content_likes')
          .select('content_id');

      final likesMap = <String, int>{};
      for (final like in likesResponse) {
        final contentIdStr = like['content_id'].toString();
        likesMap[contentIdStr] = (likesMap[contentIdStr] ?? 0) + 1;
      }

      // 🔹 تحديث likesCount بالإعجابات الإجمالية
      likesCount.addAll(likesMap);

      if (_currentUserId != null) {
        final userLikesResponse = await supabase
            .from('content_likes')
            .select('content_id')
            .eq('user_id', _currentUserId!);

        for (final like in userLikesResponse) {
          userLikes[like['content_id'].toString()] = true;
        }
      }

      // تجميع اليوميات حسب الدكتور
      final Map<int, Map<String, dynamic>> doctorsMap = {};
      for (final daily in dailysResponse) {
        final doctor = daily['doctors'] ?? {};
        final doctorId = doctor['id'] ?? daily['doctor_id'];

        if (!doctorsMap.containsKey(doctorId)) {
          doctorsMap[doctorId] = {'doctor': doctor, 'dailys': []};
        }
        doctorsMap[doctorId]!['dailys'].add(daily);

        // تأكد من تحديث likesCount لليوميات أيضاً
        likesCount[daily['id'].toString()] =
            likesMap[daily['id'].toString()] ?? 0;
      }

      // محاكاة التأخير لرؤية السكيليتون
      await Future.delayed(const Duration(milliseconds: 1500));

      setState(() {
        doctorsWithDailys = List<Map<String, dynamic>>.from(doctorsMap.values);
        List<Map<String, dynamic>> ads = List<Map<String, dynamic>>.from(
          adsResponse,
        );
        advertisements = ads;
        loading = false;
      });
    } catch (e) {
      debugPrint('Error fetching data: $e');
      setState(() => loading = false);
    }
  }

  Future<void> _fetchArticles({bool loadMore = false}) async {
    if (_loadingMoreArticles) return;

    try {
      if (loadMore) {
        _loadingMoreArticles = true;
      } else {
        setState(() => loading = true);
        _articlesPage = 0;
        _hasMoreArticles = true;
      }

      final from = _articlesPage * _articlesPerPage;

      final articlesResponse = await supabase
          .from('content')
          .select('*, doctors(name, image_url, specialization, id)')
          .eq('type', 'article')
          .order('created_at', ascending: false)
          .range(from, from + _articlesPerPage - 1);

      // 🔹 جلب الإعجابات والتعليقات للمقالات الجديدة فقط
      for (final article in articlesResponse) {
        final contentId = article['id'].toString();

        // جلب التعليقات إذا لم تكن موجودة مسبقاً
        if (!comments.containsKey(contentId)) {
          final commentsResponse = await supabase
              .from('content_comments')
              .select('*')
              .eq('content_id', article['id'])
              .order('created_at', ascending: true);

          final list = <Map<String, dynamic>>[];

          for (final c in commentsResponse) {
            Map<String, dynamic>? userData;
            Map<String, dynamic>? doctorData;

            final bool isDoctor = c['is_doctor'] == true;
            final hasUser = c['user_id'] != null;
            final hasDoctor = c['doctorId'] != null;

            // ✅ 1) تعليق من مستخدم
            if (hasUser) {
              final u = await supabase
                  .from('users')
                  .select('name')
                  .eq('id', c['user_id'])
                  .single();

              userData = {'name': u['name'] ?? "مستخدم", 'image_url': null};
            }
            // ✅ 2) تعليق من طبيب
            else if (isDoctor && hasDoctor) {
              final d = await supabase
                  .from('doctors')
                  .select('name, image_url, specialization')
                  .eq('id', c['doctorId'])
                  .single();

              doctorData = {
                'name': d['name'] ?? "طبيب",
                'image_url': d['image_url'],
                'specialization': d['specialization'],
                'verified': true,
              };
            }
            // ✅ 3) دعم فني (بدون user_id وبدون doctorId و is_doctor = false)
            else if (!isDoctor && !hasUser && !hasDoctor) {
              doctorData = {
                'name': "الدعم الفني",
                'image_url': "assets/images/support.png",
                'specialization': "",
                'verified': true,
              };
            }

            list.add({...c, 'users': userData, 'doctors': doctorData});
          }

          comments[contentId] = list;
        }

        // 🔹 تحديث عدد الإعجابات لكل مقالة
        final likesResponse = await supabase
            .from('content_likes')
            .select('content_id')
            .eq('content_id', article['id']);

        likesCount[contentId] = likesResponse.length;

        // 🔹 التحقق إذا كان المستخدم الحالي أعجب بالمقالة
        if (_currentUserId != null) {
          final userLikeResponse = await supabase
              .from('content_likes')
              .select('content_id')
              .eq('content_id', article['id'])
              .eq('user_id', _currentUserId!)
              .maybeSingle();

          userLikes[contentId] = userLikeResponse != null;
        }
      }

      setState(() {
        if (loadMore) {
          articles.addAll(List<Map<String, dynamic>>.from(articlesResponse));
        } else {
          articles = List<Map<String, dynamic>>.from(articlesResponse);
        }

        _articlesPage++;
        _hasMoreArticles = articlesResponse.length == _articlesPerPage;
        _loadingMoreArticles = false;

        if (!loadMore) {
          loading = false;
        }
      });
    } catch (e) {
      debugPrint('Error fetching articles: $e');
      setState(() {
        _loadingMoreArticles = false;
        if (!loadMore) loading = false;
      });
    }
  }

  Future<void> _toggleLike(String contentId) async {
    try {
      if (_currentUserId == null) {
        _showLoginRequiredDialog();
        return;
      }

      final isLiked = userLikes[contentId] ?? false;

      if (isLiked) {
        await supabase
            .from('content_likes')
            .delete()
            .eq('content_id', int.parse(contentId))
            .eq('user_id', _currentUserId!);

        setState(() {
          userLikes[contentId] = false;
          likesCount[contentId] = (likesCount[contentId] ?? 1) - 1;
        });
      } else {
        await supabase.from('content_likes').insert({
          'content_id': int.parse(contentId),
          'user_id': _currentUserId!,
        });

        setState(() {
          userLikes[contentId] = true;
          likesCount[contentId] = (likesCount[contentId] ?? 0) + 1;
        });
      }
    } catch (e) {
      debugPrint('Error toggling like: $e');
      _showErrorDialog('حدث خطأ في تفعيل الإعجاب');
    }
  }

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الدخول مطلوب'),
        content: const Text(
          'يجب تسجيل الدخول لإجراء هذا الإجراء. هل ترغب في تسجيل الدخول الآن؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء', style: TextStyle(color: Colors.black)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: MyColors.primaryColor,
            ),
            onPressed: () {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => OnBoarding()),
              );
            },
            child: const Text(
              'تسجيل الدخول',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('خطأ'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }

  Future<void> _addComment(String contentId, String comment) async {
    try {
      if (_currentUserId == null) {
        _showLoginRequiredDialog();
        return;
      }

      await supabase.from('content_comments').insert({
        'content_id': int.parse(contentId),
        'user_id': _currentUserId!,
        'comment': comment,
      });

      final commentsResponse = await supabase
          .from('content_comments')
          .select('*, users(name)')
          .eq('content_id', int.parse(contentId))
          .order('created_at', ascending: true);

      setState(() {
        comments[contentId] = List<Map<String, dynamic>>.from(commentsResponse);
      });
    } catch (e) {
      debugPrint('Error adding comment: $e');
      _showErrorDialog('حدث خطأ في إضافة التعليق');
    }
  }

  Future<void> shareContent(Map<String, dynamic> content) async {
    try {
      final doctor = content['doctors'] ?? {};
      final doctorName = doctor['name'] ?? 'طبيبنا';
      final contentTitle = content['title'] ?? 'محتوى طبي مميز';
      final contentDescription =
          content['description'] ?? 'استفد من هذا المحتوى الطبي القيم';
      final appUrl = 'https://your-app-download-link.com';

      final List<dynamic>? mediaUrls = content['media_urls'];
      String? firstImageUrl;

      if (mediaUrls != null && mediaUrls.isNotEmpty) {
        // فقط نأخذ أول صورة (نتأكد مو فيديو)
        final firstMedia = mediaUrls.first.toString();
        if (!firstMedia.toLowerCase().endsWith('.mp4') &&
            !firstMedia.toLowerCase().endsWith('.mov')) {
          firstImageUrl = firstMedia;
        }
      }

      String shareText =
          '''
$contentTitle
بواسطة: $doctorName
$contentDescription
حمّل التطبيق الآن:
$appUrl

#الرهف
''';

      if (firstImageUrl != null) {
        // نحمل الصورة مؤقتاً ونشاركها كصورة
        final response = await HttpClient().getUrl(Uri.parse(firstImageUrl));
        final fileData = await response.close();
        final bytes = await consolidateHttpClientResponseBytes(fileData);

        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/shared_image.jpg');
        await file.writeAsBytes(bytes);

        await Share.shareXFiles([XFile(file.path)], text: shareText);
      } else {
        // مشاركة نص فقط إذا ماكو صورة
        await Share.share(shareText);
      }
    } catch (e) {
      debugPrint('Error sharing content: $e');
    }
  }

  void _showCommentsSheet(String contentId) {
    final commentController = TextEditingController();
    List<dynamic> contentComments = List.from(comments[contentId] ?? []);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            Future<void> addLocalComment(String text) async {
              await _addComment(contentId, text);
              commentController.clear();

              final newComment = {
                'users': {'name': 'أنت', 'image_url': null},
                'comment': text,
                'is_doctor': false,
                'doctors': null,
              };

              setModalState(() {
                contentComments.add(newComment);
              });
            }

            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
                left: 16,
                right: 16,
                top: 12,
              ),
              child: SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.only(top: 6, bottom: 12),
                        child: Text(
                          'التعليقات',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),

                    Expanded(
                      child: contentComments.isEmpty
                          ? const Center(child: Text('لا توجد تعليقات بعد'))
                          : ListView.builder(
                              padding: const EdgeInsets.only(bottom: 10),
                              itemCount: contentComments.length,
                              itemBuilder: (context, index) {
                                final c = contentComments[index];
                                final bool isDoctor = c['is_doctor'] == true;

                                final doctor = c['doctors'];
                                final user = c['users'];

                                // ✅ اختيار الصورة الصحيحة
                                ImageProvider? profileImage;
                                if (isDoctor && doctor != null) {
                                  if (doctor['image_url'] != null) {
                                    profileImage = CachedNetworkImageProvider(
                                      doctor['image_url'],
                                    );
                                  } else {
                                    profileImage = const AssetImage(
                                      "assets/images/support.png",
                                    );
                                  }
                                } else if (!isDoctor && user != null) {
                                  profileImage = const AssetImage(
                                    "assets/images/profile2.png",
                                  );
                                }

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.grey[200],
                                    backgroundImage: profileImage,
                                    child: profileImage == null
                                        ? Image.asset(
                                            "assets/images/support.png",
                                            color: MyColors.greyColor,
                                          )
                                        : null,
                                  ),

                                  title: Row(
                                    children: [
                                      Text(
                                        isDoctor
                                            ? (doctor?['name'] ?? "طبيب")
                                            : (user?['name'] ?? "الدعم الفني"),
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: isDoctor
                                              ? Colors.green
                                              : Colors.black,
                                        ),
                                      ),
                                      if (isDoctor) ...[
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.verified,
                                          size: 16,
                                          color: Colors.green,
                                        ),
                                      ],
                                    ],
                                  ),

                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [Text(c['comment'] ?? '')],
                                  ),

                                  trailing: Text(
                                    _getTimeAgo(c['created_at']),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                );
                              },
                            ),
                    ),

                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 46,
                            decoration: BoxDecoration(
                              color: MyColors.backgroundColor,
                              borderRadius: BorderRadius.circular(24),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.centerRight,
                            child: TextField(
                              controller: commentController,
                              textAlign: TextAlign.right,
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                hintText: 'أضف تعليقاً...',
                                hintStyle: TextStyle(color: MyColors.greyColor),
                              ),
                              onSubmitted: (text) {
                                if (text.trim().isNotEmpty) {
                                  addLocalComment(text.trim());
                                }
                              },
                            ),
                          ),
                        ),

                        const SizedBox(width: 8),

                        GestureDetector(
                          onTap: () {
                            if (commentController.text.trim().isNotEmpty) {
                              addLocalComment(commentController.text.trim());
                            }
                          },
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              gradient: MyColors.gradientTwo,
                              borderRadius: BorderRadius.circular(26),
                              boxShadow: [MyColors.boxShadow],
                            ),
                            child: Image.asset(
                              'assets/images/masseges.png',
                              scale: 18,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 40),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void showDoctorDailysViewer(Map<String, dynamic> doctorData) {
    final doctor = doctorData['doctor'];
    final dailys = List<Map<String, dynamic>>.from(doctorData['dailys']);

    List<String> allMediaUrls = [];
    for (final daily in dailys) {
      allMediaUrls.addAll(List<String>.from(daily['media_urls'] ?? []));
    }

    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => Scaffold(
          backgroundColor: Colors.black,
          body: InstagramStoryViewer(
            mediaUrls: allMediaUrls,
            doctor: doctor,
            dailys: dailys,
            onLike: (contentId) => _toggleLike(contentId.toString()),
            userLikes: userLikes,
            likesCount: likesCount,
          ),
        ),
        transitionDuration: const Duration(milliseconds: 300),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          const curve = Curves.easeInOut;

          var tween = Tween(
            begin: begin,
            end: end,
          ).chain(CurveTween(curve: curve));

          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );
  }

  String _getTimeAgo(String? dateString) {
    if (dateString == null) return 'قبل فترة';
    try {
      final date = DateTime.parse(dateString);
      final now = DateTime.now();
      final difference = now.difference(date);
      if (difference.inMinutes < 60) {
        return 'قبل ${difference.inMinutes} دقيقة';
      } else if (difference.inHours < 24) {
        return 'قبل ${difference.inHours} ساعة';
      } else {
        return 'قبل ${difference.inDays} يوم';
      }
    } catch (e) {
      return 'قبل فترة';
    }
  }

  void _handleAdAction(String? action) async {
    debugPrint('🔹 القيمة المستلمة: "$action"');
    if (action == null || action.trim().isEmpty) {
      debugPrint('⚠️ action فارغ أو null');
      return;
    }

    try {
      if (action.startsWith('clinic:')) {
        // 🔹 حجز في العيادة
        final idStr = action.split(':').last;
        final clinicId = int.tryParse(idStr);
        if (clinicId != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) =>
                  ClinicBooking(clinicId: clinicId, currentStep: 1),
            ),
          );
        } else {
          debugPrint('❌ رقم العيادة غير صالح: $idStr');
        }
      } else if (action == 'call') {
        // 🔹 مكالمة فيديو أو صوت
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => const PhoneCallBooking()),
        );
      } else if (action == 'consultation') {
        // 🔹 فتح نافذة الاستشارة الجديدة
        widget.onConsultationTap?.call();
      } else if (action.startsWith('url:')) {
        // 🔹 فتح رابط خارجي
        final url = action.substring(4).trim();
        if (await canLaunchUrl(Uri.parse(url))) {
          await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
        } else {
          debugPrint('❌ فشل في فتح الرابط: $url');
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تعذر فتح الرابط الخارجي'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } else {
        debugPrint('⚠️ نوع الإجراء غير معروف: $action');
      }
    } catch (e) {
      debugPrint('❌ خطأ أثناء تنفيذ الإجراء: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء تنفيذ الإجراء'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    try {
      return Scaffold(
        backgroundColor: const Color(0xFFEAEAEA),
        body: RefreshIndicator(
          color: MyColors.primaryColor,
          backgroundColor: Colors.white,
          onRefresh: fetchData, // 👈 تحدث فقط عند السحب للأسفل
          child: loading
              ? BuildSkeletonLoading()
              : SingleChildScrollView(
                  controller: _scrollController,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 60),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Image.asset('assets/images/logoLight.png', scale: 10),
                        ],
                      ),
                      const SizedBox(height: 20),
                      if (advertisements.isNotEmpty)
                        SizedBox(
                          height: 150,
                          child: ListView.separated(
                            itemCount: advertisements.length,
                            scrollDirection: Axis.horizontal,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: 10),
                            itemBuilder: (context, index) {
                              final ad = advertisements[index];
                              final List<dynamic>? mediaUrls = ad['media_urls'];
                              final String? imageUrl =
                                  (mediaUrls != null && mediaUrls.isNotEmpty)
                                  ? mediaUrls.first
                                  : null;

                              return GestureDetector(
                                onTap: () {
                                  debugPrint(
                                    '🟢 تم الضغط على الإعلان ${ad['id']}',
                                  );

                                  userToken != null && userToken!.isNotEmpty
                                      ? _handleAdAction(ad['action'])
                                      : _showLoginRequiredDialog();
                                },
                                child: Container(
                                  height: 150,
                                  width:
                                      MediaQuery.of(context).size.width * 0.9,
                                  margin: EdgeInsets.only(
                                    right: index == 0 ? 20 : 0,
                                    left: index == advertisements.length - 1
                                        ? 20
                                        : 0,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(25),
                                    image: imageUrl != null
                                        ? DecorationImage(
                                            image: NetworkImage(imageUrl),
                                            fit: BoxFit.cover,
                                          )
                                        : null,
                                    color: Colors.grey[300],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),

                      const SizedBox(height: 10),
                      if (doctorsWithDailys.isNotEmpty)
                        Column(
                          children: [
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 20),
                              child: Text(
                                'اليوميات',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w300,
                                  color: MyColors.textColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              height: 200,
                              child: doctorsWithDailys.isEmpty
                                  ? const Center(
                                      child: Text('لا توجد يوميات حالياً'),
                                    )
                                  : ListView.builder(
                                      shrinkWrap: true,
                                      itemCount: doctorsWithDailys.length,
                                      scrollDirection: Axis.horizontal,
                                      itemBuilder: (context, index) {
                                        final doctorData =
                                            doctorsWithDailys[index];
                                        final doctor = doctorData['doctor'];

                                        final dailys =
                                            List<Map<String, dynamic>>.from(
                                              doctorData['dailys'],
                                            );

                                        final latestDaily = dailys.first;
                                        final mediaUrls = List<String>.from(
                                          latestDaily['media_urls'] ?? [],
                                        );
                                        final firstMedia = mediaUrls.isNotEmpty
                                            ? mediaUrls[0]
                                            : '';

                                        return GestureDetector(
                                          onTap: () => showDoctorDailysViewer(
                                            doctorData,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.all(5),
                                            height: 200,
                                            margin: index != 0
                                                ? const EdgeInsets.symmetric(
                                                    horizontal: 0,
                                                  )
                                                : const EdgeInsets.only(
                                                    left: 0,
                                                    right: 15,
                                                  ),
                                            width: 130,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(25),
                                            ),
                                            child: Stack(
                                              children: [
                                                SizedBox(
                                                  width: 130,
                                                  height: 200,
                                                  child: firstMedia.isNotEmpty
                                                      ? ClipRRect(
                                                          borderRadius:
                                                              BorderRadiusGeometry.circular(
                                                                25,
                                                              ),
                                                          child: Stack(
                                                            children: [
                                                              SizedBox(
                                                                width: double
                                                                    .infinity,
                                                                height: double
                                                                    .infinity,
                                                                child:
                                                                    _buildMediaWidget(
                                                                      firstMedia,
                                                                    ),
                                                              ),
                                                              Container(
                                                                width: double
                                                                    .infinity,
                                                                height: double
                                                                    .infinity,
                                                                color: Colors
                                                                    .transparent,
                                                              ),
                                                            ],
                                                          ),
                                                        )
                                                      : Image.asset(
                                                          'assets/images/banner2.png',
                                                          fit: BoxFit.cover,
                                                        ),
                                                ),
                                                Container(
                                                  width: 130,
                                                  height: 80,
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      colors: [
                                                        Colors.black54,
                                                        const Color(0x00000000),
                                                      ],
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.only(
                                                          topLeft:
                                                              Radius.circular(
                                                                25,
                                                              ),
                                                          topRight:
                                                              Radius.circular(
                                                                25,
                                                              ),
                                                        ),
                                                  ),
                                                ),
                                                Positioned(
                                                  top: 5,
                                                  right: 5,
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment.start,
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Container(
                                                        width: 40,
                                                        height: 40,
                                                        decoration: BoxDecoration(
                                                          boxShadow: [
                                                            MyColors.boxShadow,
                                                          ],
                                                          shape:
                                                              BoxShape.circle,
                                                          color: Colors
                                                              .transparent,
                                                          border: Border.all(
                                                            color: MyColors
                                                                .accentColor,
                                                            width: 2,
                                                          ),
                                                        ),
                                                        child: Center(
                                                          child: Container(
                                                            width: 32,
                                                            height: 32,
                                                            decoration: BoxDecoration(
                                                              shape: BoxShape
                                                                  .circle,
                                                              color:
                                                                  Colors.white,
                                                              image:
                                                                  doctor['image_url'] !=
                                                                      null
                                                                  ? DecorationImage(
                                                                      image: CachedNetworkImageProvider(
                                                                        doctor['image_url'],
                                                                      ),
                                                                      fit: BoxFit
                                                                          .cover,
                                                                    )
                                                                  : const DecorationImage(
                                                                      image: AssetImage(
                                                                        'assets/images/avatar.png',
                                                                      ),
                                                                      fit: BoxFit
                                                                          .cover,
                                                                    ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Column(
                                                        children: [
                                                          SizedBox(
                                                            width: 60,
                                                            child: Text(
                                                              doctor['name'] ??
                                                                  "اسم الدكتور",
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                    fontSize:
                                                                        12,
                                                                    color: Colors
                                                                        .white,
                                                                  ),
                                                            ),
                                                          ),
                                                          SizedBox(
                                                            width: 60,
                                                            child: Text(
                                                              _getTimeAgo(
                                                                latestDaily['created_at'],
                                                              ),
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style:
                                                                  const TextStyle(
                                                                    fontSize: 8,
                                                                    color: Colors
                                                                        .white,
                                                                  ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            const SizedBox(height: 10),
                          ],
                        ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'الخدمات',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w300,
                            color: MyColors.textColor,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 20,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: Column(
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        userToken != null &&
                                            userToken!.isNotEmpty
                                        ? Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  ClinicBooking(),
                                            ),
                                          )
                                        : _showLoginRequiredDialog(),

                                    child: Container(
                                      height: 90,
                                      decoration: BoxDecoration(
                                        boxShadow: [MyColors.boxShadow],
                                        gradient: MyColors.gradientTwo,
                                        borderRadius: BorderRadius.circular(25),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Text(
                                            'موعد بالعيادة',
                                            style: TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w500,
                                              color: Colors.white,
                                            ),
                                          ),
                                          SizedBox(width: 15),
                                          Image.asset(
                                            "assets/images/addBooking.png",
                                            scale: 15,
                                            color: MyColors.backgroundColor,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  GestureDetector(
                                    onTap: () =>
                                        userToken != null &&
                                            userToken!.isNotEmpty
                                        ? Navigator.push(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  PhoneCallBooking(),
                                            ),
                                          )
                                        : _showLoginRequiredDialog(),
                                    child: Stack(
                                      children: [
                                        Container(
                                          height: 90,
                                          decoration: BoxDecoration(
                                            gradient: MyColors.gradientOne,
                                            borderRadius: BorderRadius.circular(
                                              25,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            children: [
                                              Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    'مكالمة فديو',
                                                    style: TextStyle(
                                                      fontSize: 22,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                  Text(
                                                    'استشارة الكترونية',
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              SizedBox(width: 15),
                                              Image.asset(
                                                "assets/images/camera.png",
                                                scale: 8,
                                              ),
                                            ],
                                          ),
                                        ),
                                        Positioned(
                                          right: 10,
                                          top: 10,
                                          child: Container(
                                            height: 15,
                                            width: 30,
                                            decoration: BoxDecoration(
                                              color: MyColors.backgroundColor
                                                  .withAlpha(200),
                                              borderRadius:
                                                  BorderRadius.circular(5),
                                            ),
                                            child: const Center(
                                              child: Padding(
                                                padding: EdgeInsets.only(
                                                  bottom: 2.0,
                                                ),
                                                child: Text(
                                                  'جديد',
                                                  style: TextStyle(fontSize: 8),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 1,
                              child: GestureDetector(
                                onTap: () {
                                  userToken != null && userToken!.isNotEmpty
                                      ? widget.onConsultationTap?.call()
                                      : _showLoginRequiredDialog();
                                },

                                child: Container(
                                  height: 200,
                                  decoration: BoxDecoration(
                                    gradient: MyColors.gradientOne,
                                    borderRadius: BorderRadius.circular(25),
                                    image: const DecorationImage(
                                      image: AssetImage(
                                        'assets/images/onBoardingLogo3.png',
                                      ),
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.center,
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              SizedBox(height: 8),
                                              Text(
                                                'استشارة',
                                                style: TextStyle(
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.w500,
                                                  color: Colors.white,
                                                ),
                                              ),
                                              Text(
                                                'مجانيـــــــــــــــة',
                                                style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.w300,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                          SizedBox(height: 4),
                                          Image.asset(
                                            "assets/images/onBoarding4.png",
                                            scale: 10,
                                          ),
                                        ],
                                      ),
                                      Positioned(
                                        right: 10,
                                        top: 10,
                                        child: Container(
                                          height: 15,
                                          width: 30,
                                          decoration: BoxDecoration(
                                            color: MyColors.backgroundColor
                                                .withAlpha(200),
                                            borderRadius: BorderRadius.circular(
                                              5,
                                            ),
                                          ),
                                          child: const Center(
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                bottom: 2.0,
                                              ),
                                              child: Text(
                                                'جديد',
                                                style: TextStyle(fontSize: 8),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          'المقالات',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w300,
                            color: MyColors.textColor,
                          ),
                        ),
                      ),
                      articles.isEmpty && !loading
                          ? const Padding(
                              padding: EdgeInsets.all(20.0),
                              child: Center(
                                child: Text('لا توجد مقالات حالياً'),
                              ),
                            )
                          : ListView.separated(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              shrinkWrap: true,
                              physics: NeverScrollableScrollPhysics(),
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 40),
                              itemCount:
                                  articles.length + (_hasMoreArticles ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == articles.length) {
                                  return _loadingMoreArticles
                                      ? Padding(
                                          padding: EdgeInsets.all(20.0),
                                          child: CircularProgressIndicator(
                                            color: MyColors.greyColor,
                                          ),
                                        )
                                      : SizedBox.shrink();
                                }

                                final article = articles[index];

                                final doctor = article['doctors'] ?? {};
                                final mediaUrls = List<String>.from(
                                  article['media_urls'] ?? [],
                                );
                                final contentId = article['id'].toString();
                                final isLiked = userLikes[contentId] ?? false;
                                final likes = likesCount[contentId] ?? 0;
                                final int? doctorId =
                                    doctor['id'] ??
                                    doctor['doctors']?['id'] ??
                                    int.tryParse(
                                      article['doctor_id']?.toString() ?? '',
                                    );

                                final bool hasDailys =
                                    doctorId != null &&
                                    doctorsWithDailys.any(
                                      (d) =>
                                          d['doctor']?['id'] == doctorId &&
                                          d['dailys'] != null &&
                                          (d['dailys'] as List).isNotEmpty,
                                    );
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20.0,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.start,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          hasDailys
                                              ? GestureDetector(
                                                  onTap: () {
                                                    final matchedDoctorData =
                                                        doctorsWithDailys
                                                            .firstWhere(
                                                              (d) =>
                                                                  d['doctor']?['id'] ==
                                                                  doctorId,
                                                              orElse: () => {
                                                                'doctor':
                                                                    doctor,
                                                                'dailys':
                                                                    <
                                                                      Map<
                                                                        String,
                                                                        dynamic
                                                                      >
                                                                    >[],
                                                              },
                                                            );
                                                    showDoctorDailysViewer(
                                                      matchedDoctorData,
                                                    );
                                                  },
                                                  child: Container(
                                                    width: 50,
                                                    height: 50,
                                                    decoration: BoxDecoration(
                                                      boxShadow: [
                                                        MyColors.boxShadow,
                                                      ],
                                                      shape: BoxShape.circle,
                                                      color: Colors.transparent,
                                                      border: Border.all(
                                                        color: MyColors
                                                            .accentColor,
                                                        width: 2,
                                                      ),
                                                    ),
                                                    child: Center(
                                                      child: Container(
                                                        width: 42,
                                                        height: 42,
                                                        decoration: BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          color: Colors.white,
                                                          image:
                                                              doctor['image_url'] !=
                                                                  null
                                                              ? DecorationImage(
                                                                  image: CachedNetworkImageProvider(
                                                                    doctor['image_url'],
                                                                  ),
                                                                  fit: BoxFit
                                                                      .cover,
                                                                )
                                                              : const DecorationImage(
                                                                  image: AssetImage(
                                                                    'assets/images/avatar.png',
                                                                  ),
                                                                  fit: BoxFit
                                                                      .cover,
                                                                ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                )
                                              : GestureDetector(
                                                  onTap: () async {
                                                    int? doctorId =
                                                        doctor['id'] ??
                                                        doctor['doctors']?['id'];

                                                    if (doctorId == null) {
                                                      final doctorName =
                                                          doctor['name'];
                                                      if (doctorName != null &&
                                                          doctorName
                                                              .isNotEmpty) {
                                                        try {
                                                          final response =
                                                              await Supabase
                                                                  .instance
                                                                  .client
                                                                  .from(
                                                                    'doctors',
                                                                  )
                                                                  .select('id')
                                                                  .eq(
                                                                    'name',
                                                                    doctorName,
                                                                  )
                                                                  .maybeSingle();

                                                          if (response !=
                                                                  null &&
                                                              response['id'] !=
                                                                  null) {
                                                            doctorId =
                                                                response['id'];
                                                          }
                                                        } catch (e) {
                                                          debugPrint(
                                                            '❌ Error fetching doctor by name: $e',
                                                          );
                                                        }
                                                      }
                                                    }

                                                    if (doctorId == null) {
                                                      return;
                                                    }

                                                    Navigator.push(
                                                      context,
                                                      MaterialPageRoute(
                                                        builder: (context) =>
                                                            DoctorProfile(
                                                              doctorId:
                                                                  doctorId!,
                                                            ),
                                                      ),
                                                    );
                                                  },
                                                  child: Container(
                                                    width: 42,
                                                    height: 42,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: Colors.white,
                                                      image:
                                                          doctor['image_url'] !=
                                                              null
                                                          ? DecorationImage(
                                                              image: CachedNetworkImageProvider(
                                                                doctor['image_url'],
                                                              ),
                                                              fit: BoxFit.cover,
                                                            )
                                                          : const DecorationImage(
                                                              image: AssetImage(
                                                                'assets/images/avatar.png',
                                                              ),
                                                              fit: BoxFit.cover,
                                                            ),
                                                    ),
                                                  ),
                                                ),

                                          const SizedBox(width: 13),
                                          GestureDetector(
                                            onTap: () async {
                                              int? doctorId =
                                                  doctor['id'] ??
                                                  doctor['doctors']?['id'];

                                              if (doctorId == null) {
                                                final doctorName =
                                                    doctor['name'];
                                                if (doctorName != null &&
                                                    doctorName.isNotEmpty) {
                                                  try {
                                                    final response =
                                                        await Supabase
                                                            .instance
                                                            .client
                                                            .from('doctors')
                                                            .select('id')
                                                            .eq(
                                                              'name',
                                                              doctorName,
                                                            )
                                                            .maybeSingle();

                                                    if (response != null &&
                                                        response['id'] !=
                                                            null) {
                                                      doctorId = response['id'];
                                                    }
                                                  } catch (e) {
                                                    debugPrint(
                                                      '❌ Error fetching doctor by name: $e',
                                                    );
                                                  }
                                                }
                                              }

                                              if (doctorId == null) {
                                                return;
                                              }

                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (context) =>
                                                      DoctorProfile(
                                                        doctorId: doctorId!,
                                                      ),
                                                ),
                                              );
                                            },
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  doctor['name'] ??
                                                      "اسم الدكتور",
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    color: MyColors.textColor,
                                                  ),
                                                ),
                                                Text(
                                                  _getTimeAgo(
                                                    article['created_at'],
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color: MyColors.textColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    if (mediaUrls.isNotEmpty)
                                      AspectRatio(
                                        aspectRatio: 1,
                                        child: ArticleMediaViewer(
                                          key: ValueKey(
                                            article['id'],
                                          ), // مفتاح فريد لكل بوست
                                          mediaUrls: mediaUrls,
                                        ),
                                      ),
                                    const SizedBox(height: 10),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 20.0,
                                                  ),
                                              child: Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  IconButton(
                                                    onPressed: () =>
                                                        _toggleLike(contentId),
                                                    icon: isLiked
                                                        ? Image.asset(
                                                            "assets/images/like_filled.png",
                                                            scale: 18,
                                                            color: Colors.red,
                                                          )
                                                        : Image.asset(
                                                            "assets/images/like.png",
                                                            scale: 18,
                                                          ),
                                                  ),
                                                  IconButton(
                                                    onPressed: () =>
                                                        _showCommentsSheet(
                                                          contentId,
                                                        ),
                                                    icon: Image.asset(
                                                      "assets/images/comment.png",
                                                      scale: 20,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    onPressed: () =>
                                                        shareContent(article),
                                                    icon: Image.asset(
                                                      "assets/images/share.png",
                                                      scale: 19,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 20.0,
                                                  ),
                                              child: Row(
                                                children: [
                                                  Text(
                                                    "$likes",
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color: MyColors.textColor,
                                                    ),
                                                  ),
                                                  const Text(
                                                    " إعجاب",
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 16,
                                                      color: MyColors.textColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              if (article['title'] != null)
                                                Text(
                                                  article['title']!,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w700,
                                                    color: MyColors.textColor,
                                                  ),
                                                ),
                                              if (article['title'] != null)
                                                const SizedBox(height: 8),
                                              ExpandableText(
                                                text:
                                                    article['description'] ??
                                                    'لا يوجد محتوى',
                                                maxLines: 1,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w300,
                                                  color: MyColors.textColor,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                );
                              },
                            ),
                      const SizedBox(height: 140),
                    ],
                  ),
                ),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('❌ Error in build: $e');
      debugPrint('Stack trace: $stackTrace');
      return Scaffold(body: Center(child: Text('حدث خطأ: $e')));
    }
  }

  Widget _buildMediaWidget(String mediaUrl, {int? contentId}) {
    final isVideo =
        mediaUrl.toLowerCase().endsWith('.mp4') ||
        mediaUrl.toLowerCase().endsWith('.mov');

    if (isVideo) {
      return VideoThumbnailWithPlayer(videoUrl: mediaUrl, contentId: contentId);
    }

    return SizedBox(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(25),
        child: CachedNetworkImage(
          imageUrl: mediaUrl,
          fit: BoxFit.cover,
          placeholder: (context, url) => Container(
            color: Colors.grey[300],
            child: const Center(child: CircularProgressIndicator()),
          ),
          errorWidget: (context, url, error) => const Icon(Icons.error),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _videoControllers.clear();
    _videoInitialized.clear();
    super.dispose();
  }
}

class ArticleMediaViewer extends StatefulWidget {
  final List<String> mediaUrls;

  const ArticleMediaViewer({super.key, required this.mediaUrls});

  @override
  State<ArticleMediaViewer> createState() => _ArticleMediaViewerState();
}

class _ArticleMediaViewerState extends State<ArticleMediaViewer> {
  int _currentIndex = 0; // ✅ تعريف المتغير هنا
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _currentIndex = 0;
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipRRect(
          child: widget.mediaUrls.length == 1
              ? SizedBox(
                  width: double.infinity,
                  height: double.infinity,
                  child: _buildMediaWidget(widget.mediaUrls.first),
                )
              : PageView.builder(
                  controller: _pageController,
                  itemCount: widget.mediaUrls.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index; // ✅ تحديث الفهرس عند التغيير
                    });
                  },
                  itemBuilder: (context, index) {
                    return _buildMediaWidget(widget.mediaUrls[index]);
                  },
                ),
        ),

        // مؤشر الصفحات (يظهر فقط إذا كان هناك أكثر من صورة/فيديو)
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

  Widget _buildMediaWidget(String mediaUrl) {
    final isVideo =
        mediaUrl.toLowerCase().endsWith('.mp4') ||
        mediaUrl.toLowerCase().endsWith('.mov');

    if (isVideo) {
      return VideoThumbnailWithPlayer(videoUrl: mediaUrl);
    }

    return CachedNetworkImage(
      imageUrl: mediaUrl,
      fit: BoxFit.cover,
      placeholder: (context, url) => Container(
        color: Colors.grey[300],
        child: const Center(child: CircularProgressIndicator()),
      ),
      errorWidget: (context, url, error) => const Icon(Icons.error),
    );
  }
}

class VideoThumbnailWithPlayer extends StatefulWidget {
  final String videoUrl;
  final int? contentId;

  const VideoThumbnailWithPlayer({
    super.key,
    required this.videoUrl,
    this.contentId,
  });

  @override
  State<VideoThumbnailWithPlayer> createState() =>
      _VideoThumbnailWithPlayerState();
}

class _VideoThumbnailWithPlayerState extends State<VideoThumbnailWithPlayer> {
  VideoPlayerController? _controller;
  bool _isPlaying = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      setState(() => _isLoading = true);

      _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
        ..addListener(() {
          if (mounted) {
            setState(() => _isPlaying = _controller!.value.isPlaying);
          }
        })
        ..initialize().then((_) {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        });
    } catch (e) {
      debugPrint('Error initializing video: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _togglePlayPause() {
    if (_controller?.value.isInitialized == true) {
      setState(() {
        _isPlaying ? _controller?.pause() : _controller?.play();
      });
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _togglePlayPause,
      child: Stack(
        children: [
          // الفيديو مع Cover
          SizedBox(
            width: double.infinity,
            height: double.infinity,
            child: _controller?.value.isInitialized == true
                ? FittedBox(
                    fit: BoxFit.cover, // ✅ Cover للفيديو
                    child: SizedBox(
                      width: _controller!.value.size.width,
                      height: _controller!.value.size.height,
                      child: VideoPlayer(_controller!),
                    ),
                  )
                : Container(
                    color: Colors.grey[300],
                    child: const Center(child: CircularProgressIndicator()),
                  ),
          ),

          // Play/Pause Button
          if (!_isLoading && _controller?.value.isInitialized == true)
            Center(
              child: AnimatedOpacity(
                opacity: _isPlaying ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 300),
                child: Container(
                  width: 50,
                  height: 50,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow,
                    color: Colors.white,
                    size: 30,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SafeVideoThumbnail extends StatelessWidget {
  final String url;

  const SafeVideoThumbnail({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: VideoThumbnail.thumbnailData(
        video: url,
        imageFormat: ImageFormat.JPEG,
        maxHeight: 300,
        quality: 70,
      ),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return Container(
            decoration: BoxDecoration(color: Colors.grey[300]),
            child: const Center(child: CircularProgressIndicator()),
          );
        }

        return ClipRRect(
          child: Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
        );
      },
    );
  }
}

// باقي الكلاسات تبقى كما هي بدون تغيير
class ExpandableText extends StatefulWidget {
  final String text;
  final int maxLines;
  final TextStyle? style;

  const ExpandableText({
    super.key,
    required this.text,
    this.maxLines = 1,
    this.style,
  });

  @override
  State<ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<ExpandableText> {
  bool _expanded = false;
  bool _showMore = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final span = TextSpan(text: widget.text, style: widget.style);
        final tp = TextPainter(
          text: span,
          textDirection: TextDirection.rtl,
          maxLines: widget.maxLines,
        )..layout(maxWidth: constraints.maxWidth);

        _showMore = tp.didExceedMaxLines;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeInOut,
              child: Text(
                widget.text.isEmpty ? 'لا يوجد محتوى' : widget.text,
                textAlign: TextAlign.justify,
                maxLines: _expanded ? null : widget.maxLines,
                overflow: _expanded
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: widget.style,
              ),
            ),
            if (_showMore)
              GestureDetector(
                onTap: () => setState(() => _expanded = !_expanded),
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _expanded ? "عرض أقل" : "عرض المزيد",
                    style: TextStyle(
                      color: MyColors.primaryColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
