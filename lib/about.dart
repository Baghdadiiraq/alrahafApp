import 'package:flutter/material.dart';
import 'package:alrahaf/myColors.dart';

class About extends StatefulWidget {
  const About({super.key});

  @override
  State<About> createState() => _AboutState();
}

class _AboutState extends State<About> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _fadeHeader;
  late Animation<Offset> _slideHeader;

  // السطور التي ستظهر بالتتابع
  final List<String> _lines = const [
    'نحن مجموعة عيادات الرهف التخصصية بأمراض الجهاز الهضمي لتشخيص و علاج الإمساك المزمن و الارتجاع المعوي وحموضة المعدة والمريء.',
    'تتوزع عياداتنا في أكثر من 6 محافظات عراقية بإشراف نخبة من أهم الأطباء الاختصاص بأمراض الجهاز الهضمي والكبد.',
    'نهدف إلى تقديم خدمات طبية متقدمة وتشخيص الحالات المرضية بأحدث التقنيات الطبية المتوفرة في العالم.',
    'نسعى دوماً لنكون في طليعة مقدمي خدمات الفحص والعلاج المتخصص بالجهاز الهضمي في العراق.',
  ];

  // مُولد حركات لكل سطر
  late List<Animation<double>> _fadePerLine;
  late List<Animation<Offset>> _slidePerLine;

  @override
  void initState() {
    super.initState();

    // مدة إجمالية تعتمد على عدد السطور (كل سطر ~350ms)
    final totalDuration = Duration(milliseconds: 600 + (_lines.length * 350));
    _controller = AnimationController(vsync: this, duration: totalDuration);

    // أنيميشن العنوان (الشعار + الاسم)
    _fadeHeader = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.25, curve: Curves.easeInOut),
    );
    _slideHeader = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.0, 0.25, curve: Curves.easeOutCubic),
          ),
        );

    // أنيميشن السطور: نوزّعها على Intervals متتابعة
    _fadePerLine = [];
    _slidePerLine = [];
    final startAfterHeader = 0.25; // نبدأ بعد العنوان
    final span = 0.7; // المساحة الزمنية المخصصة لكل السطور مجتمعة
    final step = span / _lines.length;

    for (int i = 0; i < _lines.length; i++) {
      final start = startAfterHeader + (i * step);
      final end = (start + step).clamp(0.0, 1.0);

      _fadePerLine.add(
        CurvedAnimation(
          parent: _controller,
          curve: Interval(start, end, curve: Curves.easeIn),
        ),
      );

      _slidePerLine.add(
        Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _controller,
            curve: Interval(start, end, curve: Curves.easeOutCubic),
          ),
        ),
      );
    }

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildAnimatedLine(int index) {
    return FadeTransition(
      opacity: _fadePerLine[index],
      child: SlideTransition(
        position: _slidePerLine[index],
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            _lines[index],
            textAlign: TextAlign.justify,
            style: TextStyle(
              color: Colors.white.withOpacity(0.95),
              fontSize: 18,
              height: 1.7,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MyColors.backgroundColor,
      body: Stack(
        children: [
          // الخلفية المتدرجة مثل الـ OnBoarding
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

          // المحتوى
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // الشعار + الاسم (تلاشي وانزلاق خفيف)
                  FadeTransition(
                    opacity: _fadeHeader,
                    child: SlideTransition(
                      position: _slideHeader,
                      child: Column(
                        children: const [
                          // الشعار
                          _LogoBlock(),
                          SizedBox(height: 20),
                          // العنوان
                          Text(
                            'مجموعة عيادات الرهف التخصصية',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 30),

                  // نص النبذة — سطر سطر
                  for (int i = 0; i < _lines.length; i++) _buildAnimatedLine(i),

                  const SizedBox(height: 40),

                  // زر العودة
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      height: 52,
                      width: 200,
                      decoration: BoxDecoration(
                        gradient: MyColors.gradientTwo,
                        borderRadius: BorderRadius.circular(30),
                        boxShadow: [MyColors.boxShadow],
                      ),
                      child: const Center(
                        child: Text(
                          'العودة',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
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
    );
  }
}

class _LogoBlock extends StatelessWidget {
  const _LogoBlock();

  @override
  Widget build(BuildContext context) {
    return Image.asset('assets/images/logo.png', height: 120);
  }
}
