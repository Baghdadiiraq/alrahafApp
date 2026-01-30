import 'dart:io';

import 'package:alrahaf/article_media_viewer.dart';
import 'package:alrahaf/home_page.dart' hide ArticleMediaViewer;
import 'package:alrahaf/story_viewer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:alrahaf/myColors.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';

class DoctorProfile extends StatefulWidget {
  final int doctorId;

  const DoctorProfile({super.key, required this.doctorId});

  @override
  State<DoctorProfile> createState() => _DoctorProfileState();
}

class _DoctorProfileState extends State<DoctorProfile> {
  final supabase = Supabase.instance.client;

  Map<String, dynamic>? doctor;
  List<Map<String, dynamic>> doctorPosts = [];
  List<Map<String, dynamic>> doctorDailys = [];
  List<Map<String, dynamic>> doctorsWithDailys = [];
  List<Map<String, dynamic>> articles = [];

  int totalLikes = 0;
  bool loading = true;
  Map<String, bool> userLikes = {};
  Map<String, int> likesCount = {};
  Map<String, List<Map<String, dynamic>>> comments = {};
  int? _currentUserId;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserIdAndFetch();
  }

  Future<void> _loadCurrentUserIdAndFetch() async {
    final prefs = await SharedPreferences.getInstance();
    final idStr = prefs.getString('user_token');
    if (idStr != null) {
      _currentUserId = int.tryParse(idStr);
    }
    await fetchDoctorProfile();
  }

  Future<void> fetchDoctorProfile() async {
    try {
      setState(() => loading = true);

      // 🩺 جلب بيانات الطبيب فقط
      final doctorResponse = await supabase
          .from('doctors')
          .select()
          .eq('id', widget.doctorId)
          .maybeSingle();

      if (doctorResponse == null) {
        throw Exception("لم يتم العثور على الطبيب");
      }

      // 📄 جلب المقالات الخاصة بالطبيب الحالي فقط
      // 📄 جلب المقالات مع بيانات الطبيب
      final postsResponse = await supabase
          .from('content')
          .select('*, doctors(id, name, image_url)')
          .eq('doctor_id', widget.doctorId)
          .eq('type', 'article')
          .order('created_at', ascending: false);

      // 🕒 جلب اليوميات الخاصة بالطبيب (إن وجدت)
      final dailysResponse = await supabase
          .from('content')
          .select()
          .eq('doctor_id', widget.doctorId)
          .eq('type', 'daily')
          .order('created_at', ascending: false);

      // ✅ إعداد قائمة doctorsWithDailys
      final doctorWithDaily = {
        'doctor': doctorResponse,
        'dailys': List<Map<String, dynamic>>.from(dailysResponse),
      };

      // ❤️ جلب جميع الإعجابات للمحتوى الخاص بهذا الطبيب فقط
      final postIds = postsResponse.map((p) => p['id']).toList();

      final likesResponse = postIds.isEmpty
          ? []
          : await supabase
                .from('content_likes')
                .select('content_id, user_id')
                .filter('content_id', 'in', '(${postIds.join(',')})');

      final likesMap = <String, int>{};
      final userLikesMap = <String, bool>{};

      for (final like in likesResponse) {
        final cid = like['content_id'].toString();
        likesMap[cid] = (likesMap[cid] ?? 0) + 1;
        if (_currentUserId != null && like['user_id'] == _currentUserId) {
          userLikesMap[cid] = true;
        }
      }

      // 💬 جلب التعليقات فقط لمقالات هذا الطبيب
      final commentsMap = <String, List<Map<String, dynamic>>>{};
      for (final post in postsResponse) {
        final postId = post['id'].toString();
        final commentsResponse = await supabase
            .from('content_comments')
            .select('*, users(name)')
            .eq('content_id', post['id'])
            .order('created_at', ascending: true);
        commentsMap[postId] = List<Map<String, dynamic>>.from(commentsResponse);
      }

      int total = 0;
      final Map<String, int> likesCountLocal = {};
      final Map<String, bool> userLikesLocal = {};

      for (final post in postsResponse) {
        final pid = post['id'].toString();
        likesCountLocal[pid] = likesMap[pid] ?? 0;
        total += likesMap[pid] ?? 0;
        userLikesLocal[pid] = userLikesMap[pid] ?? false;
      }

      setState(() {
        doctor = doctorResponse;
        doctorPosts = List<Map<String, dynamic>>.from(postsResponse);
        doctorDailys = List<Map<String, dynamic>>.from(dailysResponse);
        doctorsWithDailys = [doctorWithDaily]; // ✅ هنا أضفها
        totalLikes = total;
        comments = commentsMap;
        userLikes = userLikesLocal;
        likesCount = likesCountLocal;
        loading = false;
      });

      print("✅ تم تحميل بيانات الطبيب فقط (${doctorResponse['name']})");
    } catch (e) {
      debugPrint('❌ خطأ أثناء تحميل الملف الشخصي للطبيب: $e');
      setState(() => loading = false);
    }
  }

  bool get hasDaily => doctorDailys.isNotEmpty;

  Future<void> _toggleLike(String contentId) async {
    try {
      if (_currentUserId == null) {
        _showLoginRequiredDialog();
        return;
      }

      final isLiked = userLikes[contentId] ?? false;

      if (isLiked) {
        // إزالة الإعجاب
        await supabase
            .from('content_likes')
            .delete()
            .eq('content_id', int.parse(contentId))
            .eq('user_id', _currentUserId!);

        setState(() {
          userLikes[contentId] = false;
          likesCount[contentId] = (likesCount[contentId] ?? 1) - 1;
          totalLikes--;
        });
      } else {
        // إضافة إعجاب
        await supabase.from('content_likes').insert({
          'content_id': int.parse(contentId),
          'user_id': _currentUserId!,
        });

        setState(() {
          userLikes[contentId] = true;
          likesCount[contentId] = (likesCount[contentId] ?? 0) + 1;
          totalLikes++;
        });
      }
    } catch (e) {
      debugPrint('❌ Error toggling like: $e');
      _showErrorDialog('حدث خطأ في تفعيل الإعجاب');
    }
  }

  Future<void> _addComment(String contentId, String commentText) async {
    try {
      if (_currentUserId == null) {
        _showLoginRequiredDialog();
        return;
      }

      await supabase.from('content_comments').insert({
        'content_id': int.parse(contentId),
        'user_id': _currentUserId!,
        'comment': commentText,
      });

      // تحديث قائمة التعليقات - استعلام مصحح
      final commentsResponse = await supabase
          .from('content_comments')
          .select('*, users(name)') // فقط name بدون image_url
          .eq('content_id', int.parse(contentId))
          .order('created_at', ascending: true);

      setState(() {
        comments[contentId] = List<Map<String, dynamic>>.from(commentsResponse);
      });
    } catch (e) {
      debugPrint('❌ Error adding comment: $e');
      _showErrorDialog('حدث خطأ في إضافة التعليق');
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
            // دالة محلية لإضافة تعليق وتحديث واجهة البوتوم شيت مباشرة
            Future<void> addLocalComment(String text) async {
              await _addComment(contentId, text);
              commentController.clear();

              // بعد إضافة التعليق، نجلب القائمة المحدثة أو نضيف التعليق محلياً
              final newComment = {
                'users': {'name': 'أنت'}, // تقدر تعدلها بإسم المستخدم الحالي
                'comment': text,
                'created_at': DateTime.now().toIso8601String(),
              };

              setModalState(() {
                contentComments.insert(0, newComment);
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
                              reverse: false,
                              padding: const EdgeInsets.only(bottom: 10),
                              itemCount: contentComments.length,
                              itemBuilder: (context, index) {
                                final comment = contentComments[index];
                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: MyColors.primaryColor,
                                    child: Image.asset(
                                      "assets/images/profile2.png",
                                    ),
                                  ),
                                  title: Text(
                                    comment['users']['name'] ?? 'مستخدم',
                                  ),
                                  subtitle: Text(comment['comment']),
                                  trailing: Text(
                                    _getTimeAgo(comment['created_at']),
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                );
                              },
                            ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        // حقل الإدخال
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
                        // زر الإرسال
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
                            child: Center(
                              child: Image.asset(
                                'assets/images/masseges.png',
                                scale: 22,
                                color: Colors.white,
                              ),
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

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الدخول مطلوب'),
        content: const Text('يجب تسجيل الدخول لتتمكن من التفاعل مع المحتوى'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // الانتقال لصفحة التسجيل
            },
            child: const Text('تسجيل الدخول'),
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

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20.0),
              child: _skeletonLoader(),
            ),
          ),
        ),
      );
    }

    if (doctor == null) {
      return const Scaffold(
        body: Center(child: Text('تعذر تحميل بيانات الطبيب')),
      );
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        surfaceTintColor: Colors.white,
        backgroundColor: Colors.white,
        title: Text(
          doctor?['name'] ?? "الملف الشخصي",
          style: const TextStyle(
            color: MyColors.textColor,
            fontWeight: FontWeight.w500,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: MyColors.textColor),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 20),

            // 👨‍⚕️ صورة الطبيب + عدد المنشورات والإعجابات
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _infoBox("المنشورات", "${doctorPosts.length}"),
                hasDaily
                    ? GestureDetector(
                        onTap: () {
                          final int? doctorId = doctor?['id'];

                          final matchedDoctorData = doctorsWithDailys
                              .firstWhere(
                                (d) => d['doctor']?['id'] == doctorId,
                                orElse: () => {
                                  'doctor': doctor,
                                  'dailys': <Map<String, dynamic>>[],
                                },
                              );
                          showDoctorDailysViewer(matchedDoctorData);
                        },
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Container(
                              width: 100,
                              height: 100,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [MyColors.boxShadow],
                                border: Border.all(
                                  color: MyColors.accentColor,
                                  width: 3,
                                ),
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  image: DecorationImage(
                                    image: doctor?['image_url'] != null
                                        ? CachedNetworkImageProvider(
                                            doctor!['image_url'],
                                          )
                                        : const AssetImage(
                                                'assets/images/avatar.png',
                                              )
                                              as ImageProvider,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                            Container(
                              width: 88,
                              height: 88,
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(shape: BoxShape.circle),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  image: DecorationImage(
                                    image: doctor?['image_url'] != null
                                        ? CachedNetworkImageProvider(
                                            doctor!['image_url'],
                                          )
                                        : const AssetImage(
                                                'assets/images/avatar.png',
                                              )
                                              as ImageProvider,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : Container(
                        width: 100,
                        height: 100,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: hasDaily ? MyColors.gradientTwo : null,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                            image: DecorationImage(
                              image: doctor?['image_url'] != null
                                  ? CachedNetworkImageProvider(
                                      doctor!['image_url'],
                                    )
                                  : const AssetImage('assets/images/avatar.png')
                                        as ImageProvider,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      ),
                _infoBox("الإعجابات", "$totalLikes"),
              ],
            ),

            const SizedBox(height: 10),
            Text(
              doctor?['name'] ?? "اسم الطبيب",
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: MyColors.textColor,
              ),
            ),
            Text(
              doctor?['specialization'] ?? "الاختصاص غير محدد",
              style: const TextStyle(fontSize: 16, color: MyColors.textColor),
            ),

            const SizedBox(height: 15),
            const Divider(),
            const SizedBox(height: 15),

            // 📰 المنشورات
            if (doctorPosts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  "لا توجد منشورات حالياً.",
                  style: TextStyle(fontSize: 16, color: MyColors.textColor),
                ),
              )
            else
              doctorPosts.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(20.0),
                      child: Center(child: Text('لا توجد مقالات حالياً')),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      physics: NeverScrollableScrollPhysics(),
                      itemCount: doctorPosts.length,
                      separatorBuilder: (_, __) => SizedBox(height: 40),
                      itemBuilder: (context, index) {
                        final article = doctorPosts[index];
                        final doctor = article['doctors'] ?? {};
                        final mediaUrls = List<String>.from(
                          article['media_urls'] ?? [],
                        );
                        final contentId = article['id'].toString();
                        final isLiked = userLikes[contentId] ?? false;
                        final likes = likesCount[contentId] ?? 0;
                        final int? doctorId = doctor['id'];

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
                                mainAxisAlignment: MainAxisAlignment.start,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  hasDailys
                                      ? GestureDetector(
                                          onTap: () {
                                            final matchedDoctorData =
                                                doctorsWithDailys.firstWhere(
                                                  (d) =>
                                                      d['doctor']?['id'] ==
                                                      doctorId,
                                                  orElse: () => {
                                                    'doctor': doctor,
                                                    'dailys':
                                                        <
                                                          Map<String, dynamic>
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
                                              boxShadow: [MyColors.boxShadow],
                                              shape: BoxShape.circle,
                                              color: Colors.transparent,
                                              border: Border.all(
                                                color: MyColors.accentColor,
                                                width: 2,
                                              ),
                                            ),
                                            child: Center(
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
                                          ),
                                        )
                                      : Container(
                                          width: 42,
                                          height: 42,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: Colors.white,
                                            image: doctor['image_url'] != null
                                                ? DecorationImage(
                                                    image:
                                                        CachedNetworkImageProvider(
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

                                  const SizedBox(width: 13),
                                  Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        doctor['name'] ?? "اسم الدكتور",
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          color: MyColors.textColor,
                                        ),
                                      ),
                                      Text(
                                        _getTimeAgo(article['created_at']),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10,
                                          color: MyColors.textColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (mediaUrls.isNotEmpty)
                              AspectRatio(
                                aspectRatio: 1,
                                child: ArticleMediaViewer(mediaUrls: mediaUrls),
                              ),
                            const SizedBox(height: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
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
                                                _showCommentsSheet(contentId),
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
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20.0,
                                      ),
                                      child: Row(
                                        children: [
                                          Text(
                                            "$likes",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                              color: MyColors.textColor,
                                            ),
                                          ),
                                          const Text(
                                            " إعجاب",
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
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
                                          overflow: TextOverflow.ellipsis,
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
    if (dateString == null) return "منذ فترة";
    try {
      final date = DateTime.parse(dateString);
      final diff = DateTime.now().difference(date);
      if (diff.inMinutes < 60) return "قبل ${diff.inMinutes} دقيقة";
      if (diff.inHours < 24) return "قبل ${diff.inHours} ساعة";
      return "قبل ${diff.inDays} يوم";
    } catch (_) {
      return "منذ فترة";
    }
  }

  Widget _infoBox(String title, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: MyColors.primaryColor,
          ),
        ),
        Text(title, style: const TextStyle(color: MyColors.textColor)),
      ],
    );
  }

  Widget _skeletonLoader() {
    return Shimmer.fromColors(
      baseColor: Colors.grey.shade300,
      highlightColor: Colors.grey.shade100,
      child: Column(
        children: [
          const SizedBox(height: 20),
          // صورة الطبيب
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _skeletonBox(width: 60, height: 60, shape: BoxShape.circle),
              _skeletonBox(width: 100, height: 100, shape: BoxShape.circle),
              _skeletonBox(width: 60, height: 60, shape: BoxShape.circle),
            ],
          ),
          const SizedBox(height: 20),
          _skeletonBox(width: 160, height: 18, radius: 8),
          const SizedBox(height: 10),
          _skeletonBox(width: 100, height: 16, radius: 8),
          const SizedBox(height: 25),
          const Divider(),
          const SizedBox(height: 25),
          // بوستات السكلتون
          Column(
            children: List.generate(3, (index) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _skeletonBox(
                          width: 45,
                          height: 45,
                          shape: BoxShape.circle,
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _skeletonBox(width: 100, height: 14, radius: 6),
                            const SizedBox(height: 6),
                            _skeletonBox(width: 60, height: 10, radius: 6),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 15),
                    _skeletonBox(
                      width: double.infinity,
                      height: 400,
                      radius: 15,
                    ),
                    const SizedBox(height: 10),
                    _skeletonBox(width: 400, height: 14, radius: 6),
                    const SizedBox(height: 6),
                    _skeletonBox(width: 150, height: 12, radius: 6),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _skeletonBox({
    double width = 100,
    double height = 20,
    double radius = 12,
    BoxShape shape = BoxShape.rectangle,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: shape == BoxShape.circle
            ? null
            : BorderRadius.circular(radius),
        shape: shape,
      ),
    );
  }
}
