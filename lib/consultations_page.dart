// consultations_page.dart
// تعرض الاستشارات (conversations) الخاصة بالمستخدم مع الحالات المختلفة
// عند الضغط تفتح صفحة المحادثة MessagingScreen(conversationId: ...)
import 'package:alrahaf/skeleton_loader.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:alrahaf/myColors.dart';
import 'package:alrahaf/messaging_screen.dart';

class ConsultationsPage extends StatefulWidget {
  final bool openDialogOnLoad;
  const ConsultationsPage({super.key, this.openDialogOnLoad = false});
  @override
  State<ConsultationsPage> createState() => ConsultationsPageState();
}

class ConsultationsPageState extends State<ConsultationsPage> {
  final supabase = Supabase.instance.client;
  bool _loading = true;
  int? _userId;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _fetch();
    if (widget.openDialogOnLoad) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        openNewConsultationDialog();
      });
    }
  }

  Future<void> _fetch() async {
    final prefs = await SharedPreferences.getInstance();
    _userId = prefs.getInt('userId');
    if (_userId == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      setState(() => _loading = true);
      final data = await supabase
          .from('conversations')
          .select('*')
          .eq('userId', _userId!)
          .order('created_at', ascending: false);
      _items = List<Map<String, dynamic>>.from(data);
    } catch (e) {
      debugPrint('❌ conversations fetch error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<int> _addConsultationAndFirstMessage(
    String title,
    String content,
  ) async {
    if (_userId == null) {
      final prefs = await SharedPreferences.getInstance();
      _userId = prefs.getInt('userId');
      if (_userId == null) throw Exception('userId مفقود');
    }

    // 1) إنشاء الاستشارة
    final conv = await supabase
        .from('conversations')
        .insert({'userId': _userId, 'title': title, 'status': 'pending'})
        .select('id')
        .single();

    final newConversationId = conv['id'] as int;

    // 2) إنشاء أول رسالة داخل هذه الاستشارة (محتوى السؤال)
    await supabase.from('messages').insert({
      'conversation_id': newConversationId,
      'sender_type': 'user',
      'content': content,
    });

    // (اختياري) تحديث updated_at أو last_message_at في conversations لو عندك عمود له
    // await supabase.from('conversations').update({'updated_at': DateTime.now().toIso8601String()})
    //   .eq('id', newConversationId);

    return newConversationId;
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'قبل لحظات';
    if (d.inMinutes < 60) return 'قبل ${d.inMinutes} دقيقة';
    if (d.inHours < 24) return 'قبل ${d.inHours} ساعة';
    if (d.inDays == 1) return 'قبل يوم';
    return 'قبل ${d.inDays} يوم';
  }

  (Color, String, String) _statusStyle(String status) {
    switch (status) {
      case 'pending':
        return (
          MyColors.waitingColor,
          'قيد الانتظار',
          'assets/images/pending.png',
        );
      case 'review':
        return (
          const Color(0xFF0a3b55),
          'قيد المراجعة',
          'assets/images/review.png',
        );
      case 'replied':
      default:
        return (MyColors.accentColor, 'تم الرد', 'assets/images/replied.png');
    }
  }

  // 🔹 دالة فتح نافذة إضافة استشارة جديدة
  void openNewConsultationDialog() {
    final titleController = TextEditingController();
    final contentController = TextEditingController();
    bool sending = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSS) {
            return Dialog(
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 25,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "إضافة استشارة جديدة",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: MyColors.primaryColor,
                        ),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: titleController,
                        textAlign: TextAlign.right,
                        decoration: InputDecoration(
                          hintText: "عنوان الاستشارة",
                          hintStyle: const TextStyle(color: MyColors.greyColor),
                          filled: true,
                          fillColor: MyColors.backgroundColor,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 15),
                      TextField(
                        controller: contentController,
                        textAlign: TextAlign.right,
                        maxLines: 5,
                        decoration: InputDecoration(
                          hintText: "اكتب سؤالك أو تفاصيل الاستشارة...",
                          hintStyle: const TextStyle(color: MyColors.greyColor),
                          filled: true,
                          fillColor: MyColors.backgroundColor,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(15),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        height: 45,
                        width: double.infinity,
                        child: AbsorbPointer(
                          absorbing: sending,
                          child: GestureDetector(
                            onTap: () async {
                              final title = titleController.text.trim();
                              final content = contentController.text.trim();
                              if (title.isEmpty || content.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      "يرجى إدخال عنوان ومحتوى الاستشارة",
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }
                              setSS(() => sending = true);
                              try {
                                // نسوي الاستشارة ثم أول رسالة ثم نتحول لصفحة المحادثة
                                final newId =
                                    await _addConsultationAndFirstMessage(
                                      title,
                                      content,
                                    );
                                if (!mounted) return;
                                Navigator.pop(ctx); // اغلاق البوب اب
                                // افتح المحادثة مباشرة
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        MessagingScreen(conversationId: newId),
                                  ),
                                );
                                // حدّث القائمة
                                _fetch();
                              } catch (e) {
                                debugPrint('❌ إضافة الاستشارة فشلت: $e');
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        "حدث خطأ أثناء إرسال الاستشارة",
                                      ),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              } finally {
                                if (mounted) setSS(() => sending = false);
                              }
                            },
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: MyColors.gradientOne,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Center(
                                child: sending
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text(
                                        "إرسال الاستشارة",
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // 🔹 دالة إرسال الاستشارة الجديدة إلى Supabase

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      backgroundColor: const Color(0xFFEAEAEA),
      body: SafeArea(
        child: _loading
            ? const ListSkeleton(count: 7)
            : (_items.isEmpty
                  ? _emptyState(context)
                  : SingleChildScrollView(
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              IconButton(
                                onPressed:
                                    openNewConsultationDialog, // 🔹 فتح البوب أب
                                icon: const Icon(Icons.add, size: 28),
                              ),
                              const Text(
                                'استشاراتي',
                                style: TextStyle(
                                  fontSize: 16,
                                  color: MyColors.primaryColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Image.asset("assets/images/chat.png", scale: 15),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ListView.separated(
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            shrinkWrap: true,
                            itemBuilder: (_, i) {
                              final c = _items[i];
                              final created =
                                  DateTime.tryParse(c['created_at'] ?? '') ??
                                  DateTime.now();
                              final (color, label, iconAsset) = _statusStyle(
                                c['status'] ?? 'pending',
                              );
                              return InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => MessagingScreen(
                                        conversationId: c['id'] as int,
                                      ),
                                    ),
                                  );
                                },
                                child: SizedBox(
                                  height: 70,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Container(
                                            width: 50,
                                            height: 50,
                                            margin: const EdgeInsets.only(
                                              right: 20,
                                              left: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(25),
                                              color: color,
                                            ),
                                            child: Center(
                                              child: Image.asset(
                                                iconAsset,
                                                scale: 13,
                                              ),
                                            ),
                                          ),
                                          Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                (c['title'] ??
                                                        'عنوان الاستشارة')
                                                    .toString(),
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  color: MyColors.textColor,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              Text(
                                                label,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: color,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 20,
                                        ),
                                        child: Text(
                                          _ago(created),
                                          style: const TextStyle(
                                            fontSize: 14,
                                            color: MyColors.greyColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                            separatorBuilder: (_, __) => const Divider(
                              color: MyColors.textColor,
                              thickness: 0.5,
                              endIndent: 20,
                              indent: 20,
                            ),
                            itemCount: _items.length,
                          ),
                          const SizedBox(height: 150),
                        ],
                      ),
                    )),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return SizedBox(
      width: MediaQuery.of(context).size.width,
      height: MediaQuery.of(context).size.height - 200,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset("assets/images/chat_empty.png", scale: 4),
          const SizedBox(height: 16),
          const Text(
            'لايوجد استشارات الى الآن',
            style: TextStyle(fontSize: 16, color: MyColors.greyColor),
          ),
          const SizedBox(height: 15),
          GestureDetector(
            onTap: openNewConsultationDialog, // 🔹 نفس الزر
            child: Container(
              padding: const EdgeInsets.only(bottom: 5),
              width: 200,
              height: 40,
              decoration: BoxDecoration(
                gradient: MyColors.gradientOne,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Center(
                child: Text(
                  'استشارة مجانية جديدة',
                  style: TextStyle(
                    fontSize: 16,
                    color: MyColors.backgroundColor,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
