import 'package:alrahaf/home.dart';
import 'package:alrahaf/myColors.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PhoneCallBooking extends StatefulWidget {
  const PhoneCallBooking({super.key});

  @override
  State<PhoneCallBooking> createState() => _PhoneCallBookingState();
}

class _PhoneCallBookingState extends State<PhoneCallBooking> {
  final supabase = Supabase.instance.client;

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  bool _loading = false;
  bool _userLoaded = false;
  int? _userId; // 🔹 تخزين userId

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');

      if (userId == null) {
        debugPrint("⚠️ لا يوجد userId مخزن في SharedPreferences");
        return;
      }

      // 🔹 جلب بيانات المستخدم من جدول users
      final response = await supabase
          .from('users')
          .select('name, phone')
          .eq('id', userId)
          .maybeSingle();

      if (response == null) {
        debugPrint("⚠️ لم يتم العثور على المستخدم في قاعدة البيانات");
        return;
      }

      setState(() {
        _nameController.text = response['name'] ?? '';
        _phoneController.text = response['phone'] ?? '';
        _userId = userId; // 🔹 حفظ userId
        _userLoaded = true;
      });

      debugPrint(
        "✅ تم تحميل بيانات المستخدم: ${response['phone']}, userId: $userId",
      );
    } catch (e) {
      debugPrint('❌ خطأ أثناء جلب بيانات المستخدم: $e');
    }
  }

  Future<void> _submitBooking() async {
    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final desc = _descriptionController.text.trim();

    if (name.isEmpty || phone.isEmpty || desc.isEmpty) {
      _showDialog('يرجى ملء جميع الحقول'); // 🔹 await هنا
      return;
    }

    if (_userId == null) {
      _showDialog(
        // 🔹 await هنا
        '❌ خطأ: لم يتم التعرف على المستخدم. يرجى تسجيل الدخول مرة أخرى.',
      );
      return;
    }

    try {
      setState(() => _loading = true);
      debugPrint('🔄 إدخال حجز جديد - userId: $_userId');

      await supabase.from('booking').insert({
        'name': name,
        'phoneNumber': phone,
        'descPain': desc,
        'doctorId': null,
        'appointment': null,
        'status': 'قيد الموافقة',
        'bookingType': 'video',
        'userId': _userId,
      });

      setState(() => _loading = false);

      // 🔹 الانتقال مباشرة بدون dialog تأكيد
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => Home(initialIndex: 1)),
        (route) => false,
      );

      _descriptionController.clear();
      debugPrint('✅ تم إضافة الحجز بنجاح للمستخدم: $_userId');
    } catch (e) {
      setState(() => _loading = false);
      debugPrint('❌ خطأ أثناء إرسال الحجز: $e');
      _showDialog('حدث خطأ أثناء إرسال الحجز: $e'); // 🔹 await هنا
    }
  }

  void _showDialog(String text) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('تنبيه'),
        content: Text(text),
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
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Container(
            width: double.infinity,
            height: double.infinity,
            decoration: BoxDecoration(gradient: MyColors.gradientOne),
            child: Image.asset(
              "assets/images/phoneCallBooking.png",
              fit: BoxFit.contain,
            ),
          ),
          if (!_userLoaded)
            const Center(child: CircularProgressIndicator(color: Colors.white))
          else
            SingleChildScrollView(
              child: Column(
                children: [
                  const SizedBox(height: 80),
                  Text(
                    "حجز مكالمة فديو",
                    style: TextStyle(
                      fontSize: 24,
                      color: MyColors.backgroundColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _textField(controller: _nameController, textHint: 'الأسم'),
                  _textField(
                    controller: _phoneController,
                    textHint: 'رقم الهاتف',
                    readOnly: true,
                    isDisabledStyle: true,
                  ),
                  _textField(
                    controller: _descriptionController,
                    textHint: 'وصف الألم',
                  ),
                  const SizedBox(height: 20),
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 20),
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          boxShadow: [MyColors.boxShadow],
                          color: MyColors.accentColor.withAlpha(10),
                          border: Border.all(
                            color: MyColors.accentColor.withAlpha(150),
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          "سيتم اختيار الطبيب المناسب لك حسب وصفك للألم لذا اجعل الوصف دقيق ثم سيتم اعلامك بموعد الأستشارة",
                          textAlign: TextAlign.justify,
                          style: TextStyle(
                            fontSize: 16.5,
                            color: MyColors.backgroundColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Positioned(
                        right: -5,
                        top: -25,
                        child: Image.asset(
                          "assets/images/phoneCallBooking2.png",
                          width: 60,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          Positioned(
            bottom: 40,
            left: 20,
            right: 20,
            child: GestureDetector(
              onTap: _loading ? null : _submitBooking,
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.symmetric(vertical: 15),
                decoration: BoxDecoration(
                  boxShadow: [MyColors.boxShadow],
                  gradient: MyColors.gradientTwo,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Center(
                  child: _loading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text(
                          "حجــــــــز",
                          style: TextStyle(
                            fontSize: 16.5,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 70,
            right: 20,
            child: IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(
                Icons.arrow_back_ios_new_outlined,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _textField({
    required String textHint,
    required TextEditingController controller,
    bool readOnly = false,
    bool isDisabledStyle = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        cursorColor: Colors.white,
        style: TextStyle(
          color: isDisabledStyle ? Colors.white70 : Colors.white,
          fontSize: 18,
        ),
        decoration: InputDecoration(
          hintText: textHint,
          hintStyle: TextStyle(
            color: isDisabledStyle ? Colors.grey[400] : Colors.white,
            fontSize: 18,
          ),
          filled: true,
          fillColor: isDisabledStyle
              ? Colors.white.withAlpha(40)
              : Colors.white.withAlpha(30),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white, width: 2),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 15,
          ),
        ),
      ),
    );
  }
}
