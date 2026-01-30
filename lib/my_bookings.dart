// ignore_for_file: use_build_context_synchronously

import 'package:alrahaf/add_booking.dart';
import 'package:alrahaf/messaging_screen.dart';
import 'package:alrahaf/myColors.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class MyBookings extends StatefulWidget {
  const MyBookings({super.key});

  @override
  State<MyBookings> createState() => _MyBookingsState();
}

class _MyBookingsState extends State<MyBookings> {
  final supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _bookings = [];
  bool _loading = true;
  int? userId;
  late bool isVideo = false;

  @override
  void initState() {
    super.initState();
    _fetchUserAndBookings();
    _setupRealtime();
  }

  void _setupRealtime() {
    supabase
        .channel('booking_changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all, // insert, update, delete
          schema: 'public',
          table: 'booking',
          callback: (payload) async {
            debugPrint(
              "📡 Realtime | Booking change detected: ${payload.toString()}",
            );

            // تأكد أن الصفحة ما زالت موجودة
            if (!mounted) return;

            await _fetchBookings();
          },
        )
        .subscribe();
  }

  /// 🔹 جلب userId من SharedPreferences ثم الحجوزات
  Future<void> _fetchUserAndBookings() async {
    final prefs = await SharedPreferences.getInstance();
    userId = prefs.getInt('userId');

    if (userId == null) {
      debugPrint("⚠️ لا يوجد userId محفوظ");
      return;
    }

    await _fetchBookings();
  }

  /// 🔹 جلب الحجوزات من Supabase
  Future<void> _fetchBookings() async {
    if (userId == null) {
      debugPrint("⚠️ لا يمكن جلب الحجوزات لأن userId = null");
      return;
    }

    try {
      if (!mounted) return;
      setState(() => _loading = true);

      final response = await supabase
          .from('booking')
          .select(
            '*, doctors(name, specialization, clinics(name, address_text, latitude, longitude, phoneNumbers))',
          )
          .eq('userId', userId!)
          .order('created_at', ascending: false);

      // 🔹 بعد الـ await لازم تتأكد الصفحة بعدها موجودة
      if (!mounted) return;

      setState(() {
        _bookings = List<Map<String, dynamic>>.from(response);
        _loading = false;
      });
    } catch (e) {
      debugPrint('❌ خطأ أثناء جلب الحجوزات: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  /// 🔹 فتح موقع العيادة على Google Maps
  Future<void> _openClinicLocation(double lat, double lng) async {
    final url = 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';
    if (await canLaunchUrl(Uri.parse(url))) {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } else {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تعذر فتح الموقع')));
    }
  }

  /// 🔹 فتح BottomSheet للتقييم بالنجوم
  void _openRatingSheet(int bookingId) {
    int selectedRate = 0;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    "قيّم الخدمة",
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 15),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final filled = index < selectedRate;
                      return IconButton(
                        onPressed: () {
                          setState(() => selectedRate = index + 1);
                        },
                        icon: Icon(
                          filled ? Icons.star : Icons.star_border,
                          size: 35,
                          color: Colors.amber,
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: selectedRate == 0
                        ? null
                        : () async {
                            try {
                              await supabase.from('booking_ratings').insert({
                                'userId': userId,
                                'bookingId': bookingId,
                                'rate': selectedRate,
                              });

                              Navigator.pop(context);

                              // 🔹 تحديث الحجوزات بعد الإرسال مباشرة
                              await _fetchBookings();

                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text("تم إرسال تقييمك بنجاح ⭐"),
                                  backgroundColor: Colors.green,
                                ),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    "حدث خطأ أثناء إرسال التقييم: $e",
                                  ),
                                  backgroundColor: Colors.red,
                                ),
                              );
                            }
                          },

                    style: ElevatedButton.styleFrom(
                      backgroundColor: MyColors.accentColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                      ),
                      minimumSize: const Size(140, 45),
                    ),
                    child: const Text(
                      "إرسال",
                      style: TextStyle(fontSize: 16, color: Colors.white),
                    ),
                  ),
                  const SizedBox(height: 15),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// 🔹 تحويل الوقت إلى صيغة عربية (ص/م)
  String _formatTime(String time24) {
    try {
      final parts = time24.split(':');
      int hour = int.parse(parts[0]);
      final minute = int.parse(parts[1]);
      final period = hour >= 12 ? 'م' : 'ص';
      if (hour > 12) hour -= 12;
      if (hour == 0) hour = 12;
      return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')} $period';
    } catch (e) {
      return time24;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEAEAEA),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _bookings.isEmpty
          ? _emptyState(context)
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(height: 60),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => AddBooking(),
                            ),
                          );
                        },
                        icon: Icon(Icons.add, size: 28),
                      ),
                      Text(
                        'حجوزاتي',
                        style: TextStyle(
                          fontSize: 16,
                          color: MyColors.primaryColor,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Image.asset("assets/images/myBookings.png", scale: 17),
                    ],
                  ),
                  SizedBox(height: 10),
                  ListView.builder(
                    physics: NeverScrollableScrollPhysics(),
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(15),
                    itemCount: _bookings.length,
                    itemBuilder: (context, index) {
                      final b = _bookings[index];

                      // 🔹 التصحيح هنا - معالجة التاريخ بشكل آمن
                      DateTime? date;
                      bool isPast = false;

                      if (b['appointment'] != null) {
                        try {
                          date = DateTime.parse(b['appointment']);
                          final today = DateTime.now();
                          isPast = date.isBefore(
                            DateTime(today.year, today.month, today.day),
                          );
                        } catch (e) {
                          debugPrint('❌ خطأ في تحويل التاريخ: $e');
                        }
                      }

                      final doctor = b['doctors'];
                      final clinic = doctor?['clinics'];

                      return _bookingCard(
                        booking: b,
                        doctor: doctor,
                        clinic: clinic,
                        isPast: isPast,
                        appointmentDate: date,
                      );
                    },
                  ),
                  SizedBox(height: 140),
                ],
              ),
            ),
    );
  }

  /// 🔹 كرت الحجز
  Widget _bookingCard({
    required Map<String, dynamic> booking,
    required Map<String, dynamic>? doctor,
    required Map<String, dynamic>? clinic,
    required bool isPast,
    required DateTime? appointmentDate,
  }) {
    final status = booking['status'] ?? '';
    final isPending = status == 'قيد الموافقة';
    final isHanging = status == 'مُعلق';
    final isConfirmed = status == 'تم الحجز';
    final isCanceled = status == 'ملغي';

    // 🔹 دوال مساعدة آمنة
    String getAppointmentText() {
      if (appointmentDate == null) return "لم يتم التحديد بعد";

      try {
        final day = appointmentDate.day;
        final month = appointmentDate.month;
        final year = appointmentDate.year;
        final weekDay = _getWeekDay(appointmentDate.weekday);

        return "$day ${_getMonthName(month)} . $year  $weekDay";
      } catch (e) {
        return "لم يتم التحديد بعد";
      }
    }

    String getDoctorAvailabilityText() {
      final doctorId = booking['doctorId'];
      if (doctorId == null) return "لم يتم التحديد بعد";

      try {
        return "من ${_formatTime('13:00')} الى ${_formatTime('18:00')}";
      } catch (e) {
        return "لم يتم التحديد بعد";
      }
    }

    Color statusColor;
    String statusText;

    if (isCanceled) {
      statusColor = Colors.grey.shade400;
      statusText = "ملغي";
    } else if (isPending) {
      statusColor = Colors.orange.shade600;
      statusText = "قيد الموافقة";
    } else if (isHanging) {
      statusColor = Colors.yellow;
      statusText = "مُعلق";
    } else {
      statusColor = MyColors.accentColor;
      statusText = "تم الحجز";
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 70,
            width: double.infinity,
            padding: EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              color: MyColors.backgroundColor,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "${booking['name'] ?? 'لا يوجد اسم'}",
                  style: TextStyle(fontSize: 13, color: MyColors.greyColor),
                ),
                Text(
                  "${booking['descPain'] ?? 'لا يوجد وصف'}",
                  style: const TextStyle(
                    color: MyColors.textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 5),
          // 🔹 معلومات الطبيب
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "${doctor?['name'] ?? 'لم يتم التحديد بعد'}",
                      style: TextStyle(
                        fontSize: 16,
                        color: MyColors.primaryColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      doctor?['specialization'] ?? '',
                      style: TextStyle(color: MyColors.greyColor, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              booking['bookingType'] == "clinic"
                  ? Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "موقع العيادة",
                            style: TextStyle(
                              color: MyColors.greyColor,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            clinic?['address_text'] ?? '',
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: MyColors.textColor,
                            ),
                          ),
                        ],
                      ),
                    )
                  : SizedBox(),
            ],
          ),
          const SizedBox(height: 5),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              booking['bookingType'] == "clinic"
                  ? Expanded(
                      child: ElevatedButton(
                        onPressed: clinic?['latitude'] != null
                            ? () => _openClinicLocation(
                                clinic!['latitude'],
                                clinic['longitude'],
                              )
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MyColors.primaryColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: const Text(
                          "عرض موقع العيادة",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    )
                  : Expanded(
                      child: ElevatedButton(
                        onPressed: () {},
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MyColors.primaryColor,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                        ),
                        child: const Text(
                          "مكالمة فديو",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
              SizedBox(width: 12),
              // حالة الحجز
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Center(
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: isHanging ? Colors.black : Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),

          // 🔹 وقت وتاريخ الحجز
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 70,
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(15),
                    color: MyColors.backgroundColor,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            "موعد الحجز",
                            style: TextStyle(
                              fontSize: 13,
                              color: MyColors.greyColor,
                            ),
                          ),
                          Text(
                            "#${booking['id']?.toString() ?? 'N/A'}",
                            style: TextStyle(
                              fontSize: 13,
                              color: MyColors.greyColor,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        getAppointmentText(),
                        style: const TextStyle(
                          color: MyColors.textColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (booking['bookingType'] == "clinic") ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    height: 70,
                    padding: EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      color: MyColors.backgroundColor,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          "تواجد الطبيب",
                          style: TextStyle(
                            fontSize: 13,
                            color: MyColors.greyColor,
                          ),
                        ),
                        Text(
                          getDoctorAvailabilityText(),
                          style: TextStyle(
                            color: MyColors.textColor,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),

          // 🔹 الأزرار السفلية
          if (isConfirmed && !isCanceled || isHanging)
            FutureBuilder<int?>(
              future: isPast
                  ? _getBookingRating(booking['id'])
                  : Future.value(null),
              builder: (context, snapshot) {
                final rating = snapshot.data;

                // 🕓 حالة الانتظار
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }

                // ⭐ إذا الحجز منتهي
                if (isPast) {
                  // إذا عنده تقييم سابق
                  if (rating != null && rating > 0) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        height: 50,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.amber.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              "تقييمك: ",
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: MyColors.textColor,
                                fontSize: 15,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: List.generate(5, (i) {
                                final filled = i < rating;
                                return Icon(
                                  filled ? Icons.star : Icons.star_border,
                                  color: Colors.amber,
                                  size: 26,
                                );
                              }),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  // إذا لا يوجد تقييم سابق
                  return Column(
                    children: [
                      SizedBox(height: 10),
                      SizedBox(
                        height: 50,
                        width: double.infinity,
                        child: GestureDetector(
                          child: Container(
                            decoration: BoxDecoration(
                              color: MyColors.backgroundColor,
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Center(
                              child: Text(
                                "تقييم الخدمة",
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: MyColors.textColor,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                          onTap: () => _openRatingSheet(booking['id']),
                        ),
                      ),
                    ],
                  );
                }

                // 💬 إذا الحجز لم يحن بعد (قبل الموعد)
                return Column(
                  children: [
                    SizedBox(height: 10),
                    SizedBox(
                      height: 50,
                      width: double.infinity,
                      child: GestureDetector(
                        child: Container(
                          decoration: BoxDecoration(
                            color: MyColors.greyColor,
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Image.asset(
                                  "assets/images/support.png",
                                  color: MyColors.backgroundColor,
                                  scale: 17,
                                ),
                                SizedBox(width: 10),
                                Text(
                                  "الدعم",
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: MyColors.backgroundColor,
                                    fontSize: 17,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => MessagingScreen(
                                bookingId: booking['id'],
                              ), // دعم
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  /// 🔹 فحص إن كان للمستخدم تقييم مسبق لهذا الحجز
  Future<int?> _getBookingRating(int bookingId) async {
    try {
      final response = await supabase
          .from('booking_ratings')
          .select('rate')
          .eq('bookingId', bookingId)
          .eq('userId', userId!)
          .maybeSingle();

      if (response == null) return null;
      return response['rate'] as int?;
    } catch (e) {
      debugPrint('⚠️ خطأ أثناء جلب التقييم: $e');
      return null;
    }
  }

  /// 🔹 واجهة فارغة
  Widget _emptyState(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset("assets/images/bookings_empty.png", scale: 4),
          const SizedBox(height: 16),
          Text(
            'لايوجد حجوزات إلى الآن',
            style: TextStyle(fontSize: 16, color: MyColors.greyColor),
          ),
          SizedBox(height: 15),
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => AddBooking()),
              );
            },
            child: Container(
              padding: EdgeInsets.only(bottom: 5),
              width: 180,
              height: 40,
              decoration: BoxDecoration(
                gradient: MyColors.gradientOne,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Text(
                  'حجز جديدة',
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

  /// 🔹 أسماء الأيام بالعربية
  String _getWeekDay(int day) {
    switch (day) {
      case 1:
        return "الإثنين";
      case 2:
        return "الثلاثاء";
      case 3:
        return "الأربعاء";
      case 4:
        return "الخميس";
      case 5:
        return "الجمعة";
      case 6:
        return "السبت";
      case 7:
      default:
        return "الأحد";
    }
  }

  /// 🔹 أسماء الأشهر بالعربية
  String _getMonthName(int month) {
    const months = [
      "يناير",
      "فبراير",
      "مارس",
      "أبريل",
      "مايو",
      "يونيو",
      "يوليو",
      "أغسطس",
      "سبتمبر",
      "أكتوبر",
      "نوفمبر",
      "ديسمبر",
    ];
    return months[month - 1];
  }
}
