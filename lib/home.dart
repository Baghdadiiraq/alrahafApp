import 'dart:ui';
import 'package:alrahaf/profile.dart';
import 'package:alrahaf/add_booking.dart';
import 'package:alrahaf/consultations_page.dart';
import 'package:alrahaf/home_page.dart';
import 'package:alrahaf/myColors.dart';
import 'package:alrahaf/my_bookings.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Home extends StatefulWidget {
  final int initialIndex;
  const Home({super.key, this.initialIndex = 0});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  late PageController _pageController;
  final GlobalKey<ConsultationsPageState> _consultationsKey =
      GlobalKey<ConsultationsPageState>();
  List<Widget>? _pages; // ⬅️ تغيير لـ nullable

  int homeCurrentIndex = 0;
  String? userToken;
  bool _isInitializing = false; // ⬅️ إضافة متغير للتحكم

  @override
  void initState() {
    super.initState();
    homeCurrentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);

    // ⬇️ استخدام Future.microtask لتأخير التهيئة حتى بعد بناء الواجهة
    Future.microtask(() {
      if (mounted && !_isInitializing) {
        _initializePages();
      }
    });
  }

  Future<void> _initializePages() async {
    // ⬇️ منع إعادة التهيئة إذا كانت جارية أو تمت بالفعل
    if (_isInitializing || (_pages != null && _pages!.isNotEmpty)) {
      return;
    }

    _isInitializing = true;

    try {
      final prefs = await SharedPreferences.getInstance();
      userToken = prefs.getString('user_token');

      if (mounted) {
        setState(() {
          // ⬇️ فقط إنشاء الصفحات إذا لم تكن موجودة
          _pages ??= [
            HomePage(
              userToken: userToken,
              onConsultationTap: _goToConsultations,
            ),
            userToken != null && userToken!.isNotEmpty
                ? MyBookings()
                : LoginFirst(),
            userToken != null && userToken!.isNotEmpty
                ? ConsultationsPage(key: _consultationsKey)
                : LoginFirst(),
            userToken != null && userToken!.isNotEmpty
                ? AccountPage()
                : LoginFirst(),
          ];
        });
      }
    } finally {
      _isInitializing = false;
    }
  }

  void _goToConsultations() async {
    setState(() => homeCurrentIndex = 2);
    _pageController.jumpToPage(2);

    // بعد الانتقال إلى صفحة الاستشارات، نستدعي نافذة إنشاء استشارة جديدة
    await Future.delayed(const Duration(milliseconds: 300));

    if (_consultationsKey.currentState != null && mounted) {
      _consultationsKey.currentState!.openNewConsultationDialog();
    }
  }

  @override
  Widget build(BuildContext context) {
    // ⬇️ إذا لم يتم تحضير الصفحات بعد، أظهر loading
    if (_pages == null) {
      return Scaffold(
        extendBody: true,
        backgroundColor: const Color(0xFFE3E3E3),
        body: Center(
          child: CircularProgressIndicator(color: MyColors.primaryColor),
        ),
      );
    }

    return Scaffold(
      extendBody: true,
      backgroundColor: const Color(0xFFE3E3E3),
      floatingActionButtonLocation:
          FloatingActionButtonLocation.miniCenterDocked,
      floatingActionButton: Container(
        width: 65,
        height: 65,
        decoration: BoxDecoration(
          boxShadow: [MyColors.boxShadow],
          gradient: MyColors.gradientTwo,
          borderRadius: BorderRadius.circular(40),
        ),
        child: FloatingActionButton(
          onPressed: () {
            if (userToken != null && userToken!.isNotEmpty) {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => AddBooking()),
              );
            } else {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => LoginFirst()),
              );
            }
          },

          backgroundColor: Colors.transparent,
          elevation: 0,
          splashColor: Colors.white.withOpacity(0.2),
          highlightElevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(40),
          ),
          child: Image.asset(
            'assets/images/addBooking.png',
            width: 32,
            height: 32,
            color: Colors.white,
          ),
        ),
      ),
      bottomNavigationBar: Padding(
        padding: Theme.of(context).platform == TargetPlatform.android
            ? const EdgeInsets.only(bottom: 20.0)
            : EdgeInsets.zero,
        child: SafeArea(
          bottom: true,
          child: Stack(
            alignment: Alignment.center,
            children: [
              BottomAppBar(
                shape: const CircularNotchedRectangle(),
                notchMargin: 8,
                height: 80,
                clipBehavior: Clip.antiAlias,
                color: Colors.transparent,
                elevation: 0,
                padding: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20.0),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(25),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: 12,
                        sigmaY: 12,
                      ), // 👈 درجة الغبش
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.55), // 👈 شفاف شوي
                          borderRadius: BorderRadius.circular(25),
                          border: Border.all(
                            color: Colors.white.withOpacity(
                              0.4,
                            ), // حافة زجاجية ناعمة
                            width: 1.5,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            // الرئيسية
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  homeCurrentIndex = 0;
                                  _pageController.jumpToPage(0);
                                });
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: homeCurrentIndex == 0
                                          ? MyColors.primaryColor
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: homeCurrentIndex == 0
                                            ? MyColors.primaryColor
                                            : MyColors.textColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Image.asset(
                                        'assets/images/home.png',
                                        width: 24,
                                        height: 24,
                                        color: homeCurrentIndex == 0
                                            ? MyColors.backgroundColor
                                            : MyColors.textColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'الرئيسية',
                                    style: TextStyle(
                                      color: homeCurrentIndex == 0
                                          ? MyColors.primaryColor
                                          : MyColors.textColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // حجوزاتي
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  homeCurrentIndex = 1;
                                  _pageController.jumpToPage(1);
                                });
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: homeCurrentIndex == 1
                                          ? MyColors.primaryColor
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: homeCurrentIndex == 1
                                            ? MyColors.primaryColor
                                            : MyColors.textColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Image.asset(
                                        'assets/images/myBookings.png',
                                        width: 24,
                                        height: 24,
                                        color: homeCurrentIndex == 1
                                            ? MyColors.backgroundColor
                                            : MyColors.textColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'حجوزاتي',
                                    style: TextStyle(
                                      color: homeCurrentIndex == 1
                                          ? MyColors.primaryColor
                                          : MyColors.textColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 50), // مساحة للفلواتينج أكتشن بوتون
                            // استشاراتي
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  homeCurrentIndex = 2;
                                  _pageController.jumpToPage(2);
                                });
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: homeCurrentIndex == 2
                                          ? MyColors.primaryColor
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: homeCurrentIndex == 2
                                            ? MyColors.primaryColor
                                            : MyColors.textColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Image.asset(
                                        'assets/images/chat.png',
                                        width: 24,
                                        height: 24,
                                        color: homeCurrentIndex == 2
                                            ? MyColors.backgroundColor
                                            : MyColors.textColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'استشاراتي',
                                    style: TextStyle(
                                      color: homeCurrentIndex == 2
                                          ? MyColors.primaryColor
                                          : MyColors.textColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // الحساب
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  homeCurrentIndex = 3;
                                  _pageController.jumpToPage(3);
                                });
                              },
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 42,
                                    height: 42,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: homeCurrentIndex == 3
                                          ? MyColors.primaryColor
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: homeCurrentIndex == 3
                                            ? MyColors.primaryColor
                                            : MyColors.textColor,
                                        width: 2,
                                      ),
                                    ),
                                    child: Center(
                                      child: Image.asset(
                                        'assets/images/person.png',
                                        width: 24,
                                        height: 24,
                                        color: homeCurrentIndex == 3
                                            ? MyColors.backgroundColor
                                            : MyColors.textColor,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    'الحساب',
                                    style: TextStyle(
                                      color: homeCurrentIndex == 3
                                          ? MyColors.primaryColor
                                          : MyColors.textColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 10,
                child: Text(
                  'حجــــــز',
                  style: TextStyle(color: MyColors.accentColor, fontSize: 16),
                ),
              ),
            ],
          ),
        ),
      ),
      body: PageView(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(), // لمنع التمرير الجانبي
        onPageChanged: (index) {
          setState(() {
            homeCurrentIndex = index;
          });
        },
        children: _pages!, // ⬅️ الآن _pages ليست null
      ),
    );
  }
}
