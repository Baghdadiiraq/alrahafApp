// ignore_for_file: depend_on_referenced_packages, use_build_context_synchronously

import 'package:alrahaf/edit_profile.dart';
import 'package:alrahaf/home.dart';
import 'package:alrahaf/messaging_screen.dart';
import 'package:alrahaf/myColors.dart';
import 'package:alrahaf/onBoarding.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  final supabase = Supabase.instance.client;
  String? _name;
  String? _phone;
  bool _loading = true;
  bool _loadingSupport = false;
  bool _confirmLogout = false;
  bool _notificationEnabled = false;

  @override
  void initState() {
    super.initState();
    _loadUserData();
    _loadNotificationStatus();
  }

  Future<void> _loadNotificationStatus() async {
    try {
      final status = OneSignal.Notifications.permission;
      if (mounted) setState(() => _notificationEnabled = status);
    } catch (e) {
      print("❌ error getting permission: $e");
    }
  }

  Future<void> _toggleNotification() async {
    final hasPermission = OneSignal.Notifications.permission;

    if (!hasPermission) {
      // يطلب الإذن
      final accepted = await OneSignal.Notifications.requestPermission(true);

      setState(() => _notificationEnabled = accepted);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            accepted ? "تم تفعيل الإشعارات 🟢" : "لم يتم السماح بالإشعارات 🔴",
          ),
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      // فقط إعلام المستخدم أنها مفعلة
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("الإشعارات مفعّلة بالفعل 🟢"),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _loadUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');
      if (userId == null) return;

      final data = await supabase
          .from('users')
          .select('name, phone')
          .eq('id', userId)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _name = data?['name'] ?? 'اسم المستخدم';
          _phone = data?['phone'] ?? 'رقم الهاتف';
          _loading = false;
        });
      }
    } catch (e) {
      debugPrint('❌ load user error: $e');
      setState(() => _loading = false);
    }
  }

  Future<void> _logout(BuildContext context) async {
    if (_confirmLogout == false) {
      setState(() => _confirmLogout = true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("اضغط مرة أخرى خلال 5 ثواني لتسجيل الخروج"),
          duration: Duration(seconds: 5),
        ),
      );

      // يرجع الوضع الطبيعي إذا ما ضغط خلال 5 ثواني
      Future.delayed(const Duration(seconds: 5), () {
        if (mounted) {
          setState(() => _confirmLogout = false);
        }
      });

      return;
    }

    // ✅ إذا ضغط مرة ثانية خلال الـ 5 ثواني → تسجيل خروج فعلي
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();

    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const Home()),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("تأكيد حذف الحساب"),
        content: const Text(
          "هل أنت متأكد من رغبتك في حذف حسابك؟ لا يمكن التراجع عن هذا الإجراء.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text("إلغاء"),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text("حذف", style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');
      if (userId == null) return;

      await supabase
          .from('users')
          .update({'isActive': 'FALSE'})
          .eq('id', userId);

      await prefs.clear();

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Home()),
      );
    } catch (e) {
      debugPrint('❌ delete account error: $e');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء حذف الحساب. حاول لاحقاً.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MyColors.backgroundColor,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 60),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            const SizedBox(height: 10),
            const Text(
              "الحساب",
              style: TextStyle(
                color: MyColors.textColor,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 20),

            // بطاقة المستخدم (الاسم + الرقم)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: MyColors.textColor),
                borderRadius: BorderRadius.circular(20),
                color: Colors.white,
              ),
              child: Row(
                children: [
                  Image.asset('assets/images/profile2.png', scale: 8),
                  const SizedBox(width: 20),

                  // 🔹 حالة التحميل
                  if (_loading)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // مستطيل يمثل الاسم
                        Container(
                          width: 140,
                          height: 18,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // مستطيل يمثل رقم الهاتف
                        Container(
                          width: 100,
                          height: 16,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ],
                    )
                  else
                    // 🔹 عند تحميل البيانات
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _name ?? 'اسم المستخدم',
                          style: const TextStyle(
                            color: MyColors.textColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          _phone ?? 'رقم الهاتف',
                          style: const TextStyle(
                            color: MyColors.greyColor,
                            fontWeight: FontWeight.w500,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // باقي عناصر الصفحة (بدون تغيير)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              width: double.infinity,
              decoration: BoxDecoration(
                border: Border.all(color: MyColors.textColor),
                borderRadius: BorderRadius.circular(20),
                color: Colors.white,
              ),
              child: Column(
                children: [
                  // تعديل الحساب
                  GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EditAccountPage(),
                        ),
                      );
                    },
                    child: Container(
                      color: Colors.white,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Image.asset(
                                'assets/images/profile.png',
                                scale: 2,
                              ),
                              const SizedBox(width: 20),
                              const Text(
                                "تعديل معلومات الحساب",
                                style: TextStyle(
                                  color: MyColors.textColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            color: MyColors.textColor,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // تفعيل الإشعارات (placeholder)
                  GestureDetector(
                    onTap: _toggleNotification,
                    child: Container(
                      color: Colors.white,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Image.asset('assets/images/bill.png', scale: 2),
                              const SizedBox(width: 20),
                              Text(
                                "تفعيل الإشعارات",
                                style: TextStyle(
                                  color: MyColors.textColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),

                          // 🔥 هنا المتغير يظهر الحالة
                          Row(
                            children: [
                              Text(
                                _notificationEnabled ? "مفعّل" : "غير مفعّل",
                                style: TextStyle(
                                  color: _notificationEnabled
                                      ? Colors.grey
                                      : Colors.grey,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(
                                Icons.arrow_forward_ios_rounded,
                                color: MyColors.textColor,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // الدعم الفني
                  GestureDetector(
                    onTap: () async {
                      final supabase = Supabase.instance.client;
                      final prefs = await SharedPreferences.getInstance();
                      final userId = prefs.getInt('userId');
                      if (userId == null) return;

                      // ✅ إظهار التحميل
                      setState(() => _loadingSupport = true);

                      try {
                        final existing = await supabase
                            .from('support')
                            .select('id')
                            .eq('userId', userId)
                            .maybeSingle();

                        int supportId;
                        if (existing != null) {
                          supportId = existing['id'] as int;
                        } else {
                          final inserted = await supabase
                              .from('support')
                              .insert({'userId': userId})
                              .select('id')
                              .single();
                          supportId = inserted['id'] as int;
                        }

                        // ✅ إيقاف التحميل والانتقال
                        if (!mounted) return;
                        setState(() => _loadingSupport = false);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                MessagingScreen(supportId: supportId),
                          ),
                        );
                      } catch (e) {
                        debugPrint('❌ support error: $e');
                        if (mounted) {
                          setState(() => _loadingSupport = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'حدث خطأ أثناء فتح الدعم. حاول لاحقاً',
                              ),
                              backgroundColor: Colors.red,
                            ),
                          );
                        }
                      }
                    },
                    child: Container(
                      color: Colors.white,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Image.asset('assets/images/help.png', scale: 2),
                              const SizedBox(width: 20),
                              const Text(
                                "الدعم",
                                style: TextStyle(
                                  color: MyColors.textColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 18,
                                ),
                              ),
                            ],
                          ),
                          // 🔹 هنا نبدل الأيقونة بعنصر متحرك
                          _loadingSupport
                              ? const SizedBox(
                                  height: 24,
                                  width: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.3,
                                    color: MyColors.primaryColor,
                                  ),
                                )
                              : const Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  color: MyColors.textColor,
                                ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // النبذة
            // GestureDetector(
            //   onTap: () {
            //     Navigator.push(
            //       context,
            //       MaterialPageRoute(builder: (_) => const About()),
            //     );
            //   },
            //   child: Container(
            //     padding: const EdgeInsets.symmetric(
            //       horizontal: 20,
            //       vertical: 20,
            //     ),
            //     width: double.infinity,
            //     decoration: BoxDecoration(
            //       border: Border.all(color: MyColors.textColor),
            //       borderRadius: BorderRadius.circular(20),
            //       color: Colors.white,
            //     ),
            //     child: Row(
            //       mainAxisAlignment: MainAxisAlignment.spaceBetween,
            //       children: [
            //         Row(
            //           children: [
            //             Image.asset('assets/images/logoLight.png', scale: 15),
            //             const SizedBox(width: 20),
            //             const Text(
            //               "نُبذة عن عيادة الرهف",
            //               style: TextStyle(
            //                 color: MyColors.textColor,
            //                 fontWeight: FontWeight.w700,
            //                 fontSize: 18,
            //               ),
            //             ),
            //           ],
            //         ),
            //         const Icon(
            //           Icons.arrow_forward_ios_rounded,
            //           color: MyColors.textColor,
            //         ),
            //       ],
            //     ),
            //   ),
            // ),
            // const SizedBox(height: 20),

            // زر تسجيل الخروج
            GestureDetector(
              onTap: () => _logout(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 20,
                ),
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: const Color(0xFFFF1100),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.logout, color: Colors.white),
                        SizedBox(width: 20),
                        Text(
                          "تسجيل خروج",
                          style: TextStyle(
                            color: MyColors.backgroundColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            GestureDetector(
              onTap: () => _deleteAccount(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 20,
                ),
                width: double.infinity,
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.red),
                  borderRadius: BorderRadius.circular(20),
                  color: Colors.white,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: const [
                        Icon(Icons.close_outlined, color: Colors.black),
                        SizedBox(width: 20),
                        Text(
                          "حذف حسابي",
                          style: TextStyle(
                            color: MyColors.textColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                      ],
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      color: Colors.black,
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

class LoginFirst extends StatelessWidget {
  const LoginFirst({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset('assets/images/bookings_empty.png', scale: 4),
            Text(
              "يرجى تسجيل الدخول أولاً",
              style: TextStyle(
                color: MyColors.textColor,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: MyColors.primaryColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 30,
                  vertical: 15,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const OnBoarding()),
                );
              },
              child: Text(
                "تسجيل الدخول",
                style: TextStyle(
                  color: MyColors.backgroundColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
