import 'package:alrahaf/skeleton_loader.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alrahaf/myColors.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

class MessagingScreen extends StatefulWidget {
  final int? conversationId; // استشارة
  final int? bookingId; // حجز
  final int? supportId; // دعم

  const MessagingScreen({
    super.key,
    this.conversationId,
    this.bookingId,
    this.supportId,
  }) : assert(
         (conversationId != null) ^ (bookingId != null) ^ (supportId != null),
         'حدد نوع محادثة واحد فقط',
       );

  @override
  State<MessagingScreen> createState() => _MessagingScreenState();
}

class _MessagingScreenState extends State<MessagingScreen> {
  final supabase = Supabase.instance.client;
  final ScrollController _scroll = ScrollController();
  final TextEditingController _controller = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  bool _loading = true;
  int? _userId;
  String? _headerTitle;
  String? _status;
  String? _statusIcon;
  Color _statusColor = MyColors.accentColor;

  List<Map<String, dynamic>> _messages = [];
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _channel?.unsubscribe();
    _channel = null;
    _scroll.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    _userId = prefs.getInt('userId');

    await _loadHeader();
    await _loadMessages();
    _subscribeRealtime();
  }

  Future<void> _loadHeader() async {
    try {
      if (widget.conversationId != null) {
        // 🔹 استشارة
        final data = await supabase
            .from('conversations')
            .select('title, status')
            .eq('id', widget.conversationId!)
            .maybeSingle();
        _headerTitle = (data?['title'] ?? 'عنوان الاستشارة').toString();
        _status = data?['status'] ?? 'pending';
        final (c, _, icon) = _statusStyle(_status!);
        _statusColor = c;
        _statusIcon = icon;
      } else if (widget.bookingId != null) {
        // 🔹 حجز
        _headerTitle = 'رقم الحجز #${widget.bookingId}';
        _status = null;
        _statusIcon = 'assets/images/replied.png';
        _statusColor = MyColors.accentColor;
      } else {
        // 🔹 دعم
        _headerTitle = 'الدعم الفني';
        _status = null;
        _statusIcon = 'assets/images/support.png';
        _statusColor = MyColors.primaryColor;
      }
    } catch (e) {
      debugPrint('header load error: $e');
    }
  }

  Future<void> _loadMessages() async {
    try {
      if (mounted) setState(() => _loading = true);

      dynamic data;
      String filterColumn = '';
      int filterValue = 0;

      if (widget.conversationId != null) {
        filterColumn = 'conversation_id';
        filterValue = widget.conversationId!;
      } else if (widget.bookingId != null) {
        filterColumn = 'bookingId';
        filterValue = widget.bookingId!;
      } else if (widget.supportId != null) {
        filterColumn = 'supportId';
        filterValue = widget.supportId!;
      }

      data = await supabase
          .from('messages')
          .select('*')
          .eq(filterColumn, filterValue)
          .order('created_at', ascending: true);

      if (mounted) {
        setState(() => _messages = List<Map<String, dynamic>>.from(data));
      }

      _jumpBottomSoon();
    } catch (e) {
      debugPrint('❌ messages fetch error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _subscribeRealtime() {
    _channel = supabase.channel('messages_changes');

    final filterColumn = widget.conversationId != null
        ? 'conversation_id'
        : widget.bookingId != null
        ? 'bookingId'
        : 'supportId';

    final filterValue =
        (widget.conversationId ?? widget.bookingId ?? widget.supportId)
            .toString();

    _channel!.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'messages',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: filterColumn,
        value: filterValue,
      ),
      callback: (payload) async {
        if (!mounted) return;
        final newRow = Map<String, dynamic>.from(payload.newRecord);
        setState(() {
          _messages.add(newRow);
        });
        await Future.delayed(const Duration(milliseconds: 200));
        _jumpBottomSoon();
      },
    );

    _channel!.subscribe();
  }

  Future<void> _makePhoneCall(String number) async {
    final Uri url = Uri(scheme: 'tel', path: number);

    try {
      await launchUrl(
        url,
        mode: LaunchMode.externalApplication, // الحل المهم
      );
    } catch (e) {
      print("❌ لا يمكن تنفيذ الاتصال: $e");
    }
  }

  void _jumpBottomSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients && mounted) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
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
          MyColors.primaryColor,
          'قيد المراجعة',
          'assets/images/review.png',
        );
      case 'replied':
      default:
        return (MyColors.accentColor, 'تم الرد', 'assets/images/replied.png');
    }
  }

  Future<void> _sendText() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _userId == null) return;

    final row = {
      'conversation_id': widget.conversationId,
      'bookingId': widget.bookingId,
      'supportId': widget.supportId,
      'sender_type': 'user',
      'content': text,
      'sender_name': null,
      'sender_image': null,
      'image_url': null,
    };

    try {
      await supabase.from('messages').insert(row);

      if (widget.conversationId != null) {
        await supabase
            .from('conversations')
            .update({'status': 'pending'})
            .eq('id', widget.conversationId!);
      }

      _controller.clear();
      setState(() {}); // 👈 هذا هو اللي يخلي الـ TextField يتفرغ فعلياً

      _jumpBottomSoon(); // اختياري
    } catch (e) {
      debugPrint('❌ send text error: $e');
    }
  }

  Future<void> _sendImage() async {
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (file == null) return;

    final bytes = await file.readAsBytes();
    final filename =
        '${DateTime.now().millisecondsSinceEpoch}_${_userId ?? 'u'}${p.extension(file.name).toLowerCase()}';

    try {
      // 🟢 رفع الصورة إلى التخزين
      await supabase.storage
          .from('messages')
          .uploadBinary(
            filename,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      final publicUrl = supabase.storage
          .from('messages')
          .getPublicUrl(filename);

      // 🟢 حفظ بيانات الرسالة
      final row = {
        'conversation_id': widget.conversationId,
        'bookingId': widget.bookingId,
        'supportId': widget.supportId,
        'sender_type': 'user',
        'content': null,
        'sender_name': null,
        'sender_image': null,
        'image_url': publicUrl,
      };

      await supabase.from('messages').insert(row);

      // 🟢 غيّر حالة المحادثة إلى "pending"
      await supabase
          .from('conversations')
          .update({'status': 'pending'})
          .eq('id', widget.conversationId!);
    } catch (e) {
      debugPrint('❌ send image error: $e');
    }
  }

  Widget _bubble(Map<String, dynamic> m) {
    final type = (m['sender_type'] ?? 'user').toString();
    final isUser = type == 'user';
    final isAdmin = type == 'admin';
    final isDoctor = type == 'doctor';

    final img = m['image_url'] as String?;
    final text = (m['content'] ?? '').toString();

    Color bg = Colors.grey.shade100;
    Color border = Colors.transparent;
    Alignment align = Alignment.centerRight;
    CrossAxisAlignment columnAlign = CrossAxisAlignment.end;

    Widget? avatar;
    Widget? header;

    if (isUser) {
      bg = Colors.grey.shade100;
      align = Alignment.centerRight;
      columnAlign = CrossAxisAlignment.end;
      avatar = _avatar('assets/images/user_avatar.png');
    } else if (isAdmin) {
      bg = Colors.white;
      align = Alignment.centerLeft;
      border = MyColors.greyColor.withOpacity(.6);
      columnAlign = CrossAxisAlignment.start;
      avatar = _avatar('assets/images/support.png');
      header = Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          'الدعم',
          style: TextStyle(color: MyColors.greyColor, fontSize: 12),
        ),
      );
    } else if (isDoctor) {
      bg = Colors.white;
      align = Alignment.centerLeft;
      columnAlign = CrossAxisAlignment.start;
      border = MyColors.accentColor.withOpacity(.6);
      avatar =
          _circleNetwork(m['sender_image'] as String?) ??
          _avatar('assets/images/logo3.png');
      final name = (m['sender_name'] ?? 'الطبيب').toString();
      header = Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          name,
          style: TextStyle(
            color: MyColors.accentColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    final bubble = Container(
      margin: isUser ? EdgeInsets.only(left: 100) : EdgeInsets.only(right: 100),
      padding: img != null
          ? EdgeInsets.symmetric(horizontal: 4, vertical: 4)
          : EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 2),
      ),
      child: Column(
        crossAxisAlignment: columnAlign,
        children: [
          if (header != null) header,
          if (img != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.network(img, width: 220, fit: BoxFit.cover),
            ),
            if (text.isNotEmpty) const SizedBox(height: 8),
          ],
          if (text.isNotEmpty)
            Text(
              text,
              textAlign: TextAlign.right,
              style: const TextStyle(
                color: MyColors.textColor,
                fontSize: 15,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              _formatTime(m['created_at']),
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ),
        ],
      ),
    );

    return Align(
      alignment: align,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          textDirection: !isUser ? TextDirection.ltr : TextDirection.ltr,
          children: [
            if (!isUser) avatar ?? const SizedBox(width: 36, height: 36),
            const SizedBox(width: 8),
            Flexible(child: bubble),
            const SizedBox(width: 8),
            if (isUser) avatar ?? const SizedBox(width: 36, height: 36),
          ],
        ),
      ),
    );
  }

  String _formatTime(dynamic ts) {
    try {
      if (ts == null) return '';
      final dt = DateTime.tryParse(ts.toString());
      if (dt == null) return '';
      final local = dt.toLocal();
      final hour = local.hour > 12 ? local.hour - 12 : local.hour;
      final minute = local.minute.toString().padLeft(2, '0');
      final period = local.hour >= 12 ? 'م' : 'ص';
      return '$hour:$minute $period';
    } catch (_) {
      return '';
    }
  }

  Widget _avatar(String asset) {
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
      ),
      child: ClipOval(child: Image.asset(asset, fit: BoxFit.cover)),
    );
  }

  Widget? _circleNetwork(String? url) {
    if (url == null || url.isEmpty) return null;
    return Container(
      width: 36,
      height: 36,
      decoration: const BoxDecoration(shape: BoxShape.circle),
      clipBehavior: Clip.antiAlias,
      child: Image.network(url, fit: BoxFit.cover),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isSupport = widget.supportId != null;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: const BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Color.fromARGB(34, 0, 0, 0),
                    blurRadius: 0,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(5),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _statusColor,
                      borderRadius: BorderRadius.circular(25),
                    ),
                    child: Image.asset(
                      _statusIcon ??
                          (isSupport
                              ? 'assets/images/support.png'
                              : 'assets/images/replied.png'),
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _headerTitle ??
                            (isSupport ? 'الدعم الفني' : 'عنوان الاستشارة'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: MyColors.textColor,
                        ),
                      ),
                      if (_status != null)
                        Text(
                          _status == 'pending'
                              ? 'قيد الانتظار'
                              : _status == 'review'
                              ? 'قيد المراجعة'
                              : 'تم الرد',
                          style: TextStyle(color: _statusColor, fontSize: 14),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          _makePhoneCall("+9647706666770");
                        },
                        icon: Icon(Icons.phone_outlined),
                        color: MyColors.greyColor,
                      ),

                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.arrow_back_ios_new_outlined),
                        color: MyColors.greyColor,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Messages
            Expanded(
              child: _loading
                  ? const _ChatSkeleton()
                  : ListView.builder(
                      controller: _scroll,
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.only(
                        bottom: 12,
                        left: 4,
                        right: 4,
                      ),
                      itemCount: _messages.length,
                      itemBuilder: (_, i) => _bubble(_messages[i]),
                    ),
            ),

            // Input bar
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    // زر صورة
                    InkWell(
                      onTap: _sendImage,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: MyColors.backgroundColor,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: Image.asset(
                            'assets/images/photos.png',
                            scale: 18,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // حقل الكتابة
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
                          controller: _controller,
                          textAlign: TextAlign.right,
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            hintText: 'اكتب رسالتك هنا ...',
                            hintStyle: TextStyle(color: MyColors.greyColor),
                          ),
                          onSubmitted: (_) => _sendText(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // زر إرسال
                    GestureDetector(
                      onTap: _sendText,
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
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatSkeleton extends StatelessWidget {
  const _ChatSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      itemCount: 10,
      itemBuilder: (_, i) {
        final right = i.isEven;
        return Align(
          alignment: right ? Alignment.centerRight : Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: right ? TextDirection.rtl : TextDirection.ltr,
              children: const [
                Skeleton(
                  height: 36,
                  width: 36,
                  radius: BorderRadius.all(Radius.circular(18)),
                ),
                SizedBox(width: 8),
                Skeleton(
                  height: 60,
                  width: 220,
                  radius: BorderRadius.all(Radius.circular(18)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
