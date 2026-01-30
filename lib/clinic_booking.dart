// ignore_for_file: use_build_context_synchronously

import 'package:alrahaf/doctor_profile.dart';
import 'package:alrahaf/home.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'myColors.dart'; // تأكد من مسار الملف الصحيح

/// صفحة حجز العيادة بأربع خطوات داخل صفحة واحدة
/// - تستقبل clinicId اختياري لفتح الصفحة على عيادة معيّنة
class ClinicBooking extends StatefulWidget {
  final int? clinicId;
  final int? currentStep;
  const ClinicBooking({super.key, this.clinicId, this.currentStep = 0});

  @override
  State<ClinicBooking> createState() => _ClinicBookingState();
}

class _ClinicBookingState extends State<ClinicBooking> {
  // Supabase client
  final supabase = Supabase.instance.client;

  // إدارة الخطوات (0..3)
  int _currentStep = 0;

  // حالة التحميل العامة لكل خطوة
  bool _loading = true;

  // بيانات المستخدم الحالي
  String _userName = '';
  String _userPhone = '';
  int? _userId;
  bool _userLoaded = false;

  // الحقول القابلة للتعديل في خطوة التأكيد
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();

  // بيانات العيادات والأطباء والخدمات والدوام
  List<Map<String, dynamic>> _clinics = [];
  Map<String, dynamic>? _selectedClinic; // العيادة المختارة
  Map<String, dynamic>?
  _selectedDoctor; // الطبيب المرتبط بالعيادة المختارة (إن وُجد)

  List<Map<String, dynamic>> _services = []; // خدمات العيادة في خطوة 2
  List<Map<String, dynamic>> _doctorSchedules = []; // جدول دوام الطبيب (خطوة 3)

  // اختيار اليوم (من اليوم الحالي + 6 أيام = 7 أيام)
  DateTime? _selectedDate;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _currentStep = widget.currentStep ?? 0;
  }

  /// تهيئة الصفحة:
  /// - جلب المستخدم الحالي (users) عبر SharedPreferences.userId
  /// - جلب قائمة العيادات + ربط الطبيب
  /// - إذا وصل clinicId اختياري: حدده تلقائياً وحضّر بياناته
  Future<void> _bootstrap() async {
    try {
      setState(() => _loading = true);

      await _loadCurrentUser();
      await _fetchClinicsWithDoctor();

      // في حال استلمنا clinicId من خارج الصفحة، حدده مباشرة
      if (widget.clinicId != null) {
        final pre = _clinics.firstWhere(
          (c) => c['id'] == widget.clinicId,
          orElse: () => {},
        );
        if (pre.isNotEmpty) {
          await _selectClinic(pre);
        }
      }

      setState(() => _loading = false);
    } catch (e) {
      setState(() => _loading = false);
      _showSnack('حدث خطأ أثناء التهيئة: $e');
    }
  }

  /// جلب المستخدم الحالي من SharedPreferences ثم جدول users
  Future<void> _loadCurrentUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final uid = prefs.getInt('userId');
      if (uid == null) {
        // إن لم يوجد userId مخزّن، نكمل بدون منع العمل، لكن خطوة التأكيد ستظهر الحقول فارغة
        debugPrint('⚠️ لا يوجد userId في SharedPreferences');
        _userLoaded = false;
        return;
      }

      final u = await supabase
          .from('users')
          .select('id, name, phone')
          .eq('id', uid)
          .maybeSingle();

      if (u == null) {
        debugPrint('⚠️ لم يتم العثور على المستخدم في جدول users');
        _userLoaded = false;
        return;
      }

      _userId = u['id'] as int?;
      _userName = (u['name'] ?? '').toString();
      _userPhone = (u['phone'] ?? '').toString();
      _nameCtrl.text = _userName; // الاسم قابل للتعديل
      _userLoaded = true;
      debugPrint('✅ تم تحميل بيانات المستخدم: $_userPhone');
    } catch (e) {
      _userLoaded = false;
      debugPrint('❌ خطأ أثناء جلب المستخدم: $e');
    }
  }

  /// جلب العيادات مع معلومات الطبيب المرتبط بها (doctor عبر clinic_id)
  /// نستخدم استعلامين لتفادي تعقيد join: clinics ثم doctors
  Future<void> _fetchClinicsWithDoctor() async {
    final clinicsResp = await supabase
        .from('clinics')
        .select('id, name, image_url, address_text, phoneNumbers')
        .order('id');

    final doctorsResp = await supabase
        .from('doctors')
        .select('id, name, specialization, image_url, clinic_id')
        .order('id');

    final clinics = List<Map<String, dynamic>>.from(clinicsResp);
    final doctors = List<Map<String, dynamic>>.from(doctorsResp);

    // اربط أول طبيب بكل عيادة (أو اتركه فارغ إذا ماكو)
    for (final c in clinics) {
      final clinicId = c['id'];
      final doctor = doctors.firstWhere(
        (d) => d['clinic_id'] == clinicId,
        orElse: () => {},
      );
      c['doctor'] = doctor.isEmpty ? null : doctor;
    }

    setState(() => _clinics = clinics);
  }

  /// اختيار عيادة: يخزن العيادة + الطبيب المرتبط ويجهز الخدمات والدوام
  Future<void> _selectClinic(Map<String, dynamic> clinic) async {
    setState(() {
      _selectedClinic = clinic;
      _selectedDoctor = clinic['doctor'];
      _services = [];
      _doctorSchedules = [];
      _selectedDate = null;
    });

    // جلب الخدمات والدوام بالتزامن (إن وُجد طبيب)
    await Future.wait([
      _fetchClinicServices(clinic['id'] as int),
      if (_selectedDoctor != null)
        _fetchDoctorSchedules((_selectedDoctor!['id'] as int)),
    ]);
  }

  /// جلب خدمات العيادة عبر clinic_services -> services
  Future<void> _fetchClinicServices(int clinicId) async {
    try {
      final resp = await supabase
          .from('clinic_services')
          .select(
            'services(id, name, image_url, benefit, procedure, description)',
          )
          .eq('clinic_id', clinicId);

      // نحول شكل النتيجة إلى قائمة خدمات صافية
      final s = (resp as List)
          .map<Map<String, dynamic>>(
            (e) => Map<String, dynamic>.from(e['services'] ?? {}),
          )
          .where((e) => e.isNotEmpty)
          .toList();

      setState(() => _services = s);
    } catch (e) {
      debugPrint('❌ خطأ بجلب الخدمات: $e');
    }
  }

  /// جلب جدول دوام الطبيب doctor_schedules
  /// ملاحظة: نفترض day_of_week: 1=السبت .. 7=الجمعة
  Future<void> _fetchDoctorSchedules(int doctorId) async {
    try {
      final resp = await supabase
          .from('doctor_schedules')
          .select('day_of_week, start_time, end_time')
          .eq('doctor_id', doctorId);

      setState(() => _doctorSchedules = List<Map<String, dynamic>>.from(resp));
    } catch (e) {
      debugPrint('❌ خطأ بجلب الدوام: $e');
    }
  }

  /// إنشاء الحجز في جدول booking
  Future<void> _submitBooking() async {
    // تحقق من الحقول المطلوبة
    if (_selectedClinic == null) {
      _showSnack('يرجى اختيار عيادة أولاً');
      return;
    }
    if (_selectedDoctor == null) {
      _showSnack('لا يوجد طبيب مرتبط بهذه العيادة');
      return;
    }
    if (_selectedDate == null) {
      _showSnack('يرجى اختيار يوم للموعد');
      return;
    }
    if (_nameCtrl.text.trim().isEmpty) {
      _showSnack('يرجى كتابة اسم المريض');
      return;
    }
    if ((_userPhone).trim().isEmpty) {
      _showSnack('رقم الهاتف غير متوفر');
      return;
    }

    try {
      setState(() => _loading = true);

      final data = {
        'name': _nameCtrl.text.trim(),
        'phoneNumber': _userPhone.trim(),
        'descPain': _descCtrl.text.trim(),
        'doctorId': _selectedDoctor!['id'],
        // نخزّن التاريخ بصيغة YYYY-MM-DD لتوافق التصميم/الفلترة
        'appointment': DateTime(
          _selectedDate!.year,
          _selectedDate!.month,
          _selectedDate!.day,
        ).toIso8601String().split('T').first,
        'status': 'قيد الموافقة',
        'bookingType': 'clinic', // تقدر تغيّرها حسب نظامك
        if (_userId != null) 'userId': _userId, // لو متوفر
      };

      await supabase.from('booking').insert(data);

      setState(() => _loading = false);
      _showDialog('تم إرسال الحجز بنجاح ✅');

      // إعادة التهيئة الخفيفة بعد الحجز (اختياري)
      setState(() {
        _currentStep = 0;
        _selectedClinic = null;
        _selectedDoctor = null;
        _services = [];
        _doctorSchedules = [];
        _selectedDate = null;
        _descCtrl.clear();
        _nameCtrl.text = _userName; // يرجع للاسم الافتراضي
      });
    } catch (e) {
      setState(() => _loading = false);
      _showDialog('حدث خطأ أثناء إرسال الحجز: $e');
    }
  }

  /// الأيام السبعة القادمة بدءًا من اليوم
  List<DateTime> _next7Days() {
    final today = DateTime.now();
    return List.generate(7, (i) {
      final d = today.add(Duration(days: i));
      return DateTime(d.year, d.month, d.day);
    });
  }

  /// تحويل day_of_week إلى اسم عربي
  String _weekdayNameArabic(DateTime d) {
    switch (d.weekday) {
      case DateTime.saturday:
        return 'السبت';
      case DateTime.sunday:
        return 'الأحد';
      case DateTime.monday:
        return 'الاثنين';
      case DateTime.tuesday:
        return 'الثلاثاء';
      case DateTime.wednesday:
        return 'الأربعاء';
      case DateTime.thursday:
        return 'الخميس';
      default:
        return 'الجمعة';
    }
  }

  /// تحويل DateTime.weekday (Mon=1..Sun=7) إلى نظامنا (Sat=1..Fri=7)
  int _weekdayToScheduleIndex(DateTime d) {
    switch (d.weekday) {
      case DateTime.saturday: // 6 في ISO، لكن هنا نريد 1
        return 1;
      case DateTime.sunday:
        return 2;
      case DateTime.monday:
        return 3;
      case DateTime.tuesday:
        return 4;
      case DateTime.wednesday:
        return 5;
      case DateTime.thursday:
        return 6;
      case DateTime.friday:
      default:
        return 7;
    }
  }

  /// إيجاد ساعات اليوم المختار من مصفوفة الدوام
  Map<String, String>? _hoursForDate(DateTime d) {
    final idx = _weekdayToScheduleIndex(d);
    final rec = _doctorSchedules.firstWhere(
      (e) => (e['day_of_week'] ?? 0) == idx,
      orElse: () => {},
    );
    if (rec.isEmpty) return null;
    final s = (rec['start_time'] ?? '').toString();
    final e = (rec['end_time'] ?? '').toString();
    return {'start': s, 'end': e};
  }

  /// تدرّج أعلى الصفحة حسب الخطوة (1=أزرق، 2=أخضر، 3/4 بنفس روح التصميم)
  LinearGradient _headerGradientForStep() {
    if (_currentStep == 0) return MyColors.gradientOne; // أزرق
    if (_currentStep == 1) return MyColors.gradientTwo; // أخضر
    // الخطوتان 3 و 4: نستخدم الأزرق بدرجات أخف/نفس الروح
    return MyColors.gradientOne;
  }

  /// نص عنوان الخطوة
  String _titleForStep() {
    switch (_currentStep) {
      case 0:
        return 'اختيار العيادة';
      case 1:
        return 'خدمات العيادة';
      case 2:
        return 'اختيار اليوم';
      default:
        return 'تأكيد الحجز';
    }
  }

  /// زر التالي/الحجز: منع الانتقال قبل الإجراء المطلوب
  void _handleNext() async {
    if (_currentStep == 0) {
      if (_selectedClinic == null) {
        _showSnack('يرجى اختيار عيادة أولاً');
        return;
      }
      // خدمات العيادة تم جلبها مسبقاً عند اختيار العيادة
      setState(() => _currentStep = 1);
      return;
    }

    if (_currentStep == 1) {
      // لا يوجد إجراء مطلوب في خطوة الخدمات
      setState(() => _currentStep = 2);
      return;
    }

    if (_currentStep == 2) {
      if (_selectedDate == null) {
        _showSnack('يرجى اختيار يوم الحجز');
        return;
      }
      setState(() => _currentStep = 3);
      return;
    }

    if (_currentStep == 3) {
      if (_descCtrl.text.trim().isEmpty) {
        _showSnack('يرجى كتابة وصف الحالة أو الأعراض');
        return;
      }
      await _submitBooking();
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(
          builder: (context) =>
              const Home(initialIndex: 1), // 👈 يفتح تبويب حجوزاتي
        ),
        (route) => false,
      );
    }
  }

  /// زر السابق
  void _handleBack() {
    if (_currentStep > 0) {
      setState(() => _currentStep--);
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final headerHeight = 240.0;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // رأس الصفحة ذو التدرّج حسب الخطوة
          Container(
            height: headerHeight,
            width: double.infinity,
            decoration: BoxDecoration(gradient: _headerGradientForStep()),
          ),

          // محتوى الخطوة الحالية داخل بطاقة بيضاء علوية
          SafeArea(
            child: Column(
              children: [
                // شريط علوي بسيط مع زر رجوع وعنوان الخطوة
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _handleBack,
                        icon: const Icon(
                          Icons.arrow_back_ios_new_outlined,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _titleForStep(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),

                // البطاقة الأساسية التي تحتوي محتوى الخطوة
                Expanded(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.only(
                      top: 12,
                      left: 12,
                      right: 12,
                    ),
                    decoration: const BoxDecoration(
                      color: MyColors.backgroundColor,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(26),
                      ),
                    ),
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : _buildStepContent(),
                  ),
                ),

                // أزرار السابق / التالي / حجز
                _BottomActionsBar(
                  step: _currentStep,
                  onBack: _handleBack,
                  onNext: _handleNext,
                  loading: _loading,
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// عرض محتوى الخطوة بناءً على _currentStep
  Widget _buildStepContent() {
    switch (_currentStep) {
      case 0:
        return _StepClinics(
          clinics: _clinics,
          selectedClinicId: _selectedClinic?['id'],
          onSelectClinic: (c) => _selectClinic(c),
        );

      case 1:
        return _StepServices(services: _services);

      case 2:
        return _StepDays(
          next7Days: _next7Days(),
          selectedDate: _selectedDate,
          getHoursForDate: _hoursForDate,
          weekdayArabic: _weekdayNameArabic,
          onSelectDate: (d) => setState(() => _selectedDate = d),
        );

      default:
        return _StepConfirm(
          clinic: _selectedClinic,
          doctor: _selectedDoctor,
          selectedDate: _selectedDate,
          nameCtrl: _nameCtrl,
          phone: _userPhone,
          descCtrl: _descCtrl,
          userLoaded: _userLoaded,
        );
    }
  }

  void _showSnack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
}

/* ========================= Widgets: الأزرار السفلية ========================= */

class _BottomActionsBar extends StatelessWidget {
  final int step;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final bool loading;

  const _BottomActionsBar({
    required this.step,
    required this.onBack,
    required this.onNext,
    required this.loading,
  });

  @override
  Widget build(BuildContext context) {
    final isFinal = step == 3;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      child: Row(
        children: [
          // زر السابق
          Expanded(
            child: GestureDetector(
              onTap: loading ? null : onBack,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: MyColors.primaryColor, width: 1.5),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(
                    'السابق',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.bold,
                      color: MyColors.primaryColor.withOpacity(0.95),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          // زر التالي/حجز
          Expanded(
            child: GestureDetector(
              onTap: loading ? null : onNext,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: isFinal
                      ? MyColors.gradientTwo
                      : MyColors.gradientOne,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: isFinal ? [MyColors.boxShadow] : [],
                ),
                child: Center(
                  child: loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2.5,
                          ),
                        )
                      : Text(
                          isFinal ? 'حجـــــــــز' : 'التالـــــــــــي',
                          style: const TextStyle(
                            fontSize: 16.5,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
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

/* ========================= Widgets: خطوة اختيار العيادة ========================= */

class _StepClinics extends StatelessWidget {
  final List<Map<String, dynamic>> clinics;
  final int? selectedClinicId;
  final Function(Map<String, dynamic>) onSelectClinic;

  const _StepClinics({
    required this.clinics,
    required this.selectedClinicId,
    required this.onSelectClinic,
  });

  @override
  Widget build(BuildContext context) {
    if (clinics.isEmpty) {
      return const Center(child: Text('لا توجد عيادات حالياً'));
    }

    return SingleChildScrollView(
      child: Column(
        children: clinics.map((c) {
          final selected = selectedClinicId == c['id'];
          return _ClinicCard(
            clinic: c,
            selected: selected,
            onTap: () => onSelectClinic(c),
          );
        }).toList(),
      ),
    );
  }
}

/// كرت العيادة (اسم العيادة + أرقام الحجز + صورة + الطبيب + اختصاصه + الموقع كتابة)
class _ClinicCard extends StatelessWidget {
  final Map<String, dynamic> clinic;
  final bool selected;
  final VoidCallback onTap;

  const _ClinicCard({
    required this.clinic,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final doctor = clinic['doctor'];
    final imageUrl = (clinic['image_url'] ?? '').toString();
    final clinicName = (clinic['name'] ?? '').toString();
    final addressText = (clinic['address_text'] ?? '').toString();
    final phoneNumbers = clinic['phoneNumbers'];

    // نص أرقام الحجز (يدعم List أو String بفواصل)
    final String phonesText = (() {
      if (phoneNumbers == null) return 'غير محدد';
      if (phoneNumbers is List) {
        return phoneNumbers
            .map((e) => e.toString().trim())
            .where((s) => s.isNotEmpty)
            .join('  •  ');
      }
      final s = phoneNumbers.toString();
      if (s.contains(',')) {
        return s
            .split(',')
            .map((e) => e.trim())
            .where((t) => t.isNotEmpty)
            .join('  •  ');
      }
      return s;
    })();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? MyColors.accentColor.withOpacity(0.2)
              : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? MyColors.accentColor : Colors.grey.shade300,
            width: selected ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // صورة العيادة
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: imageUrl.isEmpty
                  ? Container(
                      width: double.infinity,
                      height: 70,
                      color: Colors.grey.shade200,
                      child: const Icon(
                        Icons.local_hospital,
                        color: MyColors.primaryColor,
                      ),
                    )
                  : CachedNetworkImage(
                      imageUrl: imageUrl,
                      width: double.infinity,
                      height: 140,
                      fit: BoxFit.cover,
                      placeholder: (context, url) => Container(
                        height: 140,
                        color: Colors.grey.shade200,
                        child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      errorWidget: (context, url, error) => Container(
                        height: 140,
                        color: Colors.grey.shade200,
                        child: const Icon(
                          Icons.broken_image,
                          color: Colors.red,
                        ),
                      ),
                    ),
            ),
            const SizedBox(height: 12),

            // بيانات العيادة
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  clinicName,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          DoctorProfile(doctorId: doctor['id']),
                    ),
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: MyColors.backgroundColor.withAlpha(180),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: ClipOval(
                            child: CachedNetworkImage(
                              imageUrl: "${doctor['image_url']}",
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${doctor['name']}',
                                style: TextStyle(color: MyColors.textColor),
                              ),
                              Text(
                                '${doctor['specialization']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: MyColors.textColor.withOpacity(0.6),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.location_on,
                      size: 18,
                      color: MyColors.accentColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        addressText.isEmpty ? 'الموقع غير محدد' : addressText,
                        style: TextStyle(color: MyColors.textColor),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(
                      Icons.call,
                      size: 18,
                      color: MyColors.accentColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        phonesText,
                        style: TextStyle(color: MyColors.textColor),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/* ========================= Widgets: خطوة الخدمات ========================= */

class _StepServices extends StatelessWidget {
  final List<Map<String, dynamic>> services;

  const _StepServices({required this.services});

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) {
      return const Center(child: Text('لا توجد خدمات لهذه العيادة حالياً'));
    }

    return SingleChildScrollView(
      child: Column(
        children: services.map((s) => _ServiceCard(service: s)).toList(),
      ),
    );
  }
}

/// كرت الخدمة (صورة + اسم + الفائدة + الإجراء + وصف)
class _ServiceCard extends StatelessWidget {
  final Map<String, dynamic> service;
  const _ServiceCard({required this.service});

  @override
  Widget build(BuildContext context) {
    final imageUrl = (service['image_url'] ?? '').toString();
    final name = (service['name'] ?? '').toString();
    final benefit = (service['benefit'] ?? '').toString();
    final procedure = (service['procedure'] ?? '').toString();
    final description = (service['description'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade200,
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: CachedNetworkImage(
              imageUrl: imageUrl,
              height: 180,
              width: double.infinity,
              fit: BoxFit.cover,
              placeholder: (context, url) => Container(
                height: 180,
                color: Colors.grey.shade200,
                child: const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
              errorWidget: (context, url, error) => Container(
                height: 180,
                color: Colors.grey.shade200,
                child: const Icon(Icons.broken_image, color: Colors.red),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              children: [
                // تفاصيل الخدمة
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (benefit.isNotEmpty) _bulletLine('الفائدة', benefit),
                    if (procedure.isNotEmpty) _bulletLine('الإجراء', procedure),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        description,
                        style: TextStyle(
                          color: MyColors.textColor.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  Widget _bulletLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ', style: TextStyle(fontSize: 18)),
          Expanded(
            child: RichText(
              textAlign: TextAlign.justify,
              text: TextSpan(
                text: '$label: ',

                style: TextStyle(
                  fontFamily: 'DIN',
                  color: MyColors.textColor.withOpacity(0.95),
                  fontWeight: FontWeight.w700,
                ),
                children: [
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      color: MyColors.textColor.withOpacity(0.9),
                      fontWeight: FontWeight.w400,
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

/* ========================= Widgets: خطوة اختيار اليوم ========================= */

class _StepDays extends StatelessWidget {
  final List<DateTime> next7Days;
  final DateTime? selectedDate;
  final Map<String, String>? Function(DateTime) getHoursForDate;
  final String Function(DateTime) weekdayArabic;
  final Function(DateTime) onSelectDate;

  const _StepDays({
    required this.next7Days,
    required this.selectedDate,
    required this.getHoursForDate,
    required this.weekdayArabic,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    if (next7Days.isEmpty) {
      return const Center(child: Text('لا توجد أيام متاحة'));
    }

    return SingleChildScrollView(
      child: Column(
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: next7Days.map((d) {
              final hours = getHoursForDate(d);
              final available =
                  hours != null &&
                  ((hours['start'] ?? '').toString().isNotEmpty ||
                      (hours['end'] ?? '').toString().isNotEmpty);

              final isSelected =
                  selectedDate != null &&
                  selectedDate!.year == d.year &&
                  selectedDate!.month == d.month &&
                  selectedDate!.day == d.day;

              return GestureDetector(
                onTap: available ? () => onSelectDate(d) : null,
                child: _DayCard(
                  date: d,
                  weekday: weekdayArabic(d),
                  available: available,
                  selected: isSelected,
                  start: hours?['start'] ?? '',
                  end: hours?['end'] ?? '',
                ),
              );
            }).toList(),
          ),
          SizedBox(height: 30),
        ],
      ),
    );
  }
}

/// كرت اليوم (اسم اليوم + التاريخ + ساعات الدوام / غير متاح)
class _DayCard extends StatelessWidget {
  final DateTime date;
  final String weekday;
  final bool available;
  final bool selected;
  final String start;
  final String end;

  const _DayCard({
    required this.date,
    required this.weekday,
    required this.available,
    required this.selected,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final bg = selected
        ? MyColors.accentColor.withAlpha(30)
        : (available ? Colors.white : Colors.grey.shade200);

    final border = selected
        ? MyColors.accentColor
        : (available ? Colors.grey.shade300 : Colors.grey.shade400);

    final txt = MyColors.textColor;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,

            children: [
              Text(
                weekday,
                style: TextStyle(
                  color: txt,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              Text(
                '${date.day}/${date.month}',
                style: TextStyle(color: txt.withOpacity(0.9), fontSize: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            available
                ? 'من ${_formatTime(start)} إلى ${_formatTime(end)}'
                : 'غير متاح',
            style: TextStyle(
              color: available ? txt : Colors.red.shade600,
              fontSize: 18,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// دالة تحويل الوقت من "HH:mm" إلى "h:mm ص/م"
String _formatTime(String time24) {
  if (time24.isEmpty) return '';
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

/* ========================= Widgets: خطوة التأكيد ========================= */

class _StepConfirm extends StatelessWidget {
  final Map<String, dynamic>? clinic;
  final Map<String, dynamic>? doctor;
  final DateTime? selectedDate;
  final TextEditingController nameCtrl;
  final String phone; // غير قابل للتعديل
  final TextEditingController descCtrl;
  final bool userLoaded;

  const _StepConfirm({
    required this.clinic,
    required this.doctor,
    required this.selectedDate,
    required this.nameCtrl,
    required this.phone,
    required this.descCtrl,
    required this.userLoaded,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        children: [
          if (clinic != null)
            _ConfirmCardClinic(clinic: clinic!, doctor: doctor),
          if (selectedDate != null) _ConfirmCardDay(date: selectedDate!),

          // حقول الاسم/الهاتف/وصف الألم
          _ConfirmTextField(
            controller: nameCtrl,
            hint: 'اسم المريض',
            readOnly: false, // قابل للتعديل حسب طلبك
          ),
          _ConfirmTextField(
            controller: TextEditingController(text: phone),
            hint: 'رقم الهاتف',
            readOnly: true, // غير قابل للتعديل
            isDisabledStyle: true,
          ),
          _ConfirmTextField(
            controller: descCtrl,
            hint: 'وصف الألم',
            maxLines: 3,
          ),

          if (!userLoaded)
            const Padding(
              padding: EdgeInsets.only(top: 8.0),
              child: Text(
                '⚠️ لم يتم العثور على مستخدم حالي — سيتم الحجز بدون ربط userId',
                style: TextStyle(fontSize: 12, color: Colors.redAccent),
              ),
            ),

          const SizedBox(height: 40),
          // ملاحظة توعوية
          _ConfirmNote(
            text:
                'الحجز لا يعني موعد دخولك للطبيب، وانما هو طلب للحجز وسيتم التواصل معك لتأكيد الموعد،ويكون الدخول حسب الأسبقية',
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// كرت تأكيد: العيادة + الطبيب
class _ConfirmCardClinic extends StatelessWidget {
  final Map<String, dynamic> clinic;
  final Map<String, dynamic>? doctor;

  const _ConfirmCardClinic({required this.clinic, required this.doctor});

  @override
  Widget build(BuildContext context) {
    final imageUrl = (clinic['image_url'] ?? '').toString();
    final clinicName = (clinic['name'] ?? '').toString();
    final addressText = (clinic['address_text'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // صورة العيادة
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: imageUrl.isEmpty
                ? Container(
                    width: double.infinity,
                    height: 70,
                    color: Colors.grey.shade200,
                    child: const Icon(
                      Icons.local_hospital,
                      color: MyColors.primaryColor,
                    ),
                  )
                : CachedNetworkImage(
                    imageUrl: imageUrl,
                    width: double.infinity,
                    height: 140,
                    fit: BoxFit.cover,
                    placeholder: (context, url) => Container(
                      height: 140,
                      color: Colors.grey.shade200,
                      child: const Center(
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                    errorWidget: (context, url, error) => Container(
                      height: 140,
                      color: Colors.grey.shade200,
                      child: const Icon(Icons.broken_image, color: Colors.red),
                    ),
                  ),
          ),
          const SizedBox(height: 12),

          // بيانات العيادة
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                clinicName,
                style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) =>
                        DoctorProfile(doctorId: doctor!['id']),
                  ),
                ),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: MyColors.backgroundColor.withAlpha(180),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        height: 40,
                        child: ClipOval(
                          child: CachedNetworkImage(
                            imageUrl: "${doctor!['image_url']}",
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 6,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${doctor!['name']}',
                              style: TextStyle(color: MyColors.textColor),
                            ),
                            Text(
                              '${doctor!['specialization']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: MyColors.textColor.withOpacity(0.6),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.location_on,
                    size: 18,
                    color: MyColors.accentColor,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      addressText.isEmpty ? 'الموقع غير محدد' : addressText,
                      style: TextStyle(color: MyColors.textColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// كرت تأكيد: اليوم المختار
class _ConfirmCardDay extends StatelessWidget {
  final DateTime date;
  const _ConfirmCardDay({required this.date});

  @override
  Widget build(BuildContext context) {
    final weekday = _weekdayArabic(date);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.event_available,
            color: MyColors.accentColor,
            size: 30,
          ),
          const SizedBox(width: 12),
          Text(
            '$weekday  ${date.day}/${date.month}/${date.year}',
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  static String _weekdayArabic(DateTime d) {
    switch (d.weekday) {
      case DateTime.saturday:
        return 'السبت';
      case DateTime.sunday:
        return 'الأحد';
      case DateTime.monday:
        return 'الاثنين';
      case DateTime.tuesday:
        return 'الثلاثاء';
      case DateTime.wednesday:
        return 'الأربعاء';
      case DateTime.thursday:
        return 'الخميس';
      default:
        return 'الجمعة';
    }
  }
}

/// حقل نص لخطوة التأكيد (يحترم ألوان المشروع)
class _ConfirmTextField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final bool readOnly;
  final bool isDisabledStyle;
  final int maxLines;

  const _ConfirmTextField({
    required this.controller,
    required this.hint,
    this.readOnly = false,
    this.isDisabledStyle = false,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = isDisabledStyle ? Colors.black87 : MyColors.textColor;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        maxLines: maxLines,
        style: TextStyle(
          color: textColor,
          fontSize: 16.5,
          fontWeight: FontWeight.w500,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: isDisabledStyle ? Colors.grey[600] : Colors.grey[700],
            fontSize: 16,
          ),
          filled: true,
          fillColor: isDisabledStyle ? Colors.grey.shade200 : Colors.white,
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
            borderSide: const BorderSide(
              color: MyColors.primaryColor,
              width: 1.8,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}

/// ملاحظة توعوية داخل خطوة التأكيد
class _ConfirmNote extends StatelessWidget {
  final String text;
  const _ConfirmNote({required this.text});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MyColors.accentColor.withOpacity(0.2),
            border: Border.all(
              color: MyColors.accentColor.withOpacity(0.6),
              width: 1.6,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            text,
            textAlign: TextAlign.justify,
            style: const TextStyle(
              fontSize: 15.5,
              color: MyColors.textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Positioned(
          right: 10,
          top: -16,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              gradient: MyColors.gradientTwo,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: Colors.white),
                SizedBox(width: 4),
                Text(
                  'ملاحظة',
                  style: TextStyle(color: Colors.white, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
