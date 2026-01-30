import 'package:alrahaf/login.dart';
import 'package:alrahaf/myColors.dart';
import 'package:flutter/material.dart';

class OnBoarding extends StatefulWidget {
  const OnBoarding({super.key});

  @override
  State<OnBoarding> createState() => _OnBoardingState();
}

class _OnBoardingState extends State<OnBoarding>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<Offset> _textAnimation;
  late Animation<Offset> _imageAnimation;

  int _currentPage = 0;

  final List<String> _images = [
    "assets/images/onBoarding1.png",
    "assets/images/onBoarding2.png",
    "assets/images/onBoarding3.png",
  ];

  final List<Map<String, String>> _pageData = [
    {
      'preTitle': "مرحباً بكم في",
      'title': "تطبيــق الرهــف الطبــــي",
      'subtitle': "بوابتكم نحوا رعاية صحية متطورة\nوسلسة الأستخدام",
    },
    {
      'preTitle': "ابرز خدماتنا",
      'title': "مكالمة فديو",
      'subtitle':
          "استشارات طبية عبر مكالمات الفيديو\nمع أفضل الأطباء المتخصصين",
    },
    {
      'preTitle': "ابرز خدماتنا",
      'title': "استشارة مجانية",
      'subtitle': "احصل على استشارة طبية أولية\nمجانية مع فريقنا الطبي المختص",
    },
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );

    _setupAnimations();
    _startAnimation();
  }

  void _setupAnimations() {
    _textAnimation = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );

    _imageAnimation = Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeOutCubic,
          ),
        );
  }

  void _startAnimation() {
    _animationController.reset();
    _animationController.forward();
  }

  void _nextPage() async {
    if (_currentPage < 2) {
      await _animationController.reverse();
      setState(() {
        _currentPage++;
      });
      _startAnimation();
    } else if (_currentPage == 2) {
      // الانتقال إلى صفحة التسجيل الجديدة
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const AuthScreen()),
      );
    }
  }

  void _previousPage() async {
    if (_currentPage > 0) {
      await _animationController.reverse();
      setState(() {
        _currentPage--;
      });
      _startAnimation();
    }
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.6, 1.0],
                colors: [
                  Color(0xFF269CB0),
                  Color.fromARGB(255, 21, 81, 114),
                  Color(0xFF0a3b55),
                ],
              ),
            ),
          ),

          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Image.asset("assets/images/onBoardingLogo2.png"),
          ),

          _buildCurrentImage(),

          AnimatedPositioned(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            left: _currentPage == 3 ? -130 : -50,
            right: 0,
            bottom: _currentPage == 3 ? -170 : 0,
            child: Image.asset("assets/images/onBoardingLogo.png"),
          ),

          if (_currentPage != 3) _buildOnBoardingText(),

          if (_currentPage == 3)
            Positioned(bottom: -20, child: _buildAuthButton()),

          if (_currentPage != 3)
            Positioned(bottom: 40, child: _buildNavigationButtons()),
        ],
      ),
    );
  }

  Widget _buildOnBoardingText() {
    return Positioned(
      bottom: 140,
      child: SlideTransition(
        position: _textAnimation,
        child: Column(
          children: [
            Text(
              _pageData[_currentPage]['preTitle']!,
              style: TextStyle(
                color: MyColors.textColor,
                fontSize: 20,
                fontWeight: FontWeight.w300,
              ),
            ),
            Text(
              _pageData[_currentPage]['title']!,
              style: TextStyle(
                color: MyColors.primaryColor,
                fontSize: 32,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              _pageData[_currentPage]['subtitle']!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: MyColors.textColor,
                fontSize: 20,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAuthButton() {
    return SlideTransition(
      position: _textAnimation,
      child: GestureDetector(
        onTap: _nextPage,
        child: Container(
          width: MediaQuery.of(context).size.width - 80,
          height: 50,
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            gradient: MyColors.gradientOne,
            borderRadius: BorderRadius.circular(30),
          ),
          child: const Center(
            child: Text(
              "بدء الاستخدام",
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentImage() {
    return AnimatedPositioned(
      duration: const Duration(milliseconds: 300),
      left: _getImageLeft(_currentPage),
      right: _getImageRight(_currentPage),
      top: _getImageTop(_currentPage),
      bottom: _getImageBottom(_currentPage),
      child: SlideTransition(
        position: _imageAnimation,
        child: Image.asset(
          _images[_currentPage],
          width: _getImageWidth(_currentPage),
          height: _getImageHeight(_currentPage),
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  double _getImageLeft(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return 10;
      case 1:
        return 0;
      case 2:
        return 10;
      case 3:
        return 0;
      default:
        return 0;
    }
  }

  double _getImageRight(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return 10;
      case 1:
        return 0;
      case 2:
        return 20;
      case 3:
        return 0;
      default:
        return 0;
    }
  }

  double _getImageTop(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return MediaQuery.of(context).size.height * 0.15;
      case 1:
        return MediaQuery.of(context).size.height * 0.1;
      case 2:
        return MediaQuery.of(context).size.height * 0.2;
      case 3:
        return MediaQuery.of(context).size.height * 0.15;
      default:
        return MediaQuery.of(context).size.height * 0.15;
    }
  }

  double _getImageBottom(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return MediaQuery.of(context).size.height * 0.25;
      case 1:
        return MediaQuery.of(context).size.height * 0.25;
      case 2:
        return MediaQuery.of(context).size.height * 0.35;
      case 3:
        return MediaQuery.of(context).size.height * 0.01;
      default:
        return MediaQuery.of(context).size.height * 0.25;
    }
  }

  double? _getImageWidth(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return null;
      case 1:
        return MediaQuery.of(context).size.width * 1;
      case 2:
        return MediaQuery.of(context).size.width * 0.85;
      case 3:
        return MediaQuery.of(context).size.width * 0.7;
      default:
        return null;
    }
  }

  double? _getImageHeight(int pageIndex) {
    switch (pageIndex) {
      case 0:
        return MediaQuery.of(context).size.height * 0.5;
      case 1:
        return MediaQuery.of(context).size.height * 0.6;
      case 2:
        return MediaQuery.of(context).size.height * 0.55;
      case 3:
        return MediaQuery.of(context).size.height * 0.5;
      default:
        return MediaQuery.of(context).size.height * 0.5;
    }
  }

  Widget _buildNavigationButtons() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: _nextPage,
          child: Container(
            width:
                MediaQuery.of(context).size.width -
                (_currentPage > 0 ? 170 : 40),
            height: 50,
            padding: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              gradient: MyColors.gradientOne,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Center(
              child: Text(
                _currentPage == 2 ? "انطلق" : "التالي",
                style: TextStyle(
                  color: MyColors.backgroundColor,
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        if (_currentPage > 0)
          GestureDetector(
            onTap: _previousPage,
            child: Container(
              width: 120,
              height: 50,
              margin: const EdgeInsets.only(right: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: MyColors.primaryColor, width: 2),
                borderRadius: BorderRadius.circular(30),
              ),
              child: Center(
                child: Text(
                  "السابق",
                  style: TextStyle(
                    color: MyColors.primaryColor,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
