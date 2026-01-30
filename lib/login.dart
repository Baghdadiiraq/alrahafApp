// ignore_for_file: deprecated_member_use, avoid_print

import 'dart:convert';
import 'package:alrahaf/home.dart';
import 'package:alrahaf/myColors.dart';
import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  String _authMode = "login";
  int _countdown = 60;
  bool _countdownActive = false;
  bool _isLoading = false;
  late Timer _timer;

  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  // final TextEditingController _ageController = TextEditingController();
  final TextEditingController _otpController = TextEditingController();

  String? _selectedGender;
  // final List<String> _genders = ['ذكر', 'أنثى'];

  int _resendCount = 0;
  final supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadResendCount();
  }

  @override
  void dispose() {
    if (_countdownActive) _timer.cancel();
    _phoneController.dispose();
    _nameController.dispose();
    // _ageController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _loadResendCount() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _resendCount = prefs.getInt('resend_count') ?? 0;
    });
  }

  Future<void> _saveResendCount(int count) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('resend_count', count);
  }

  Future<void> _saveUserData(Map<String, dynamic> userData) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_token', userData['id'].toString());
    await prefs.setInt('userId', userData['id']);
  }

  String normalizePhone(String phone) {
    phone = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (phone.startsWith('0')) phone = phone.substring(1);
    return phone;
  }

  void _startCountdown() {
    final minutes = _resendCount + 1;
    setState(() {
      _countdown = minutes * 60;
      _countdownActive = true;
    });

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      setState(() {
        if (_countdown > 0) {
          _countdown--;
        } else {
          _countdownActive = false;
          timer.cancel();
        }
      });
    });
  }

  Future<void> sendOtpMessage(String formattedPhone, String otpCode) async {
    final url = Uri.parse("https://gateway.standingtech.com/api/v4/sms/send");

    final payload = {
      "recipient": formattedPhone.replaceFirst("+", ""),
      "sender_id": "AlRahaf",
      "type": "whatsapp",
      "message": otpCode,
      "lang": "ar",
    };

    try {
      final response = await http.post(
        url,
        headers: {
          "Authorization":
              "Bearer 574|5058ec1a156b8f4bb21e8dc74cc0e2be5c061bc38f16cfe40e540a95a5b777bf",
          "Content-Type": "application/json",
          "Accept": "application/json",
        },
        body: jsonEncode(payload),
      );

      print("📨 BulkSMS Response ${response.statusCode}: ${response.body}");

      if (response.statusCode == 200 || response.statusCode == 201) {
        print("✅ تم إرسال OTP بنجاح عبر BulkSMS Iraq!");
      } else {
        print("❌ فشل إرسال OTP: ${response.body}");
      }
    } catch (e) {
      print("⚠️ خطأ أثناء إرسال الرسالة: $e");
    }
  }

  Future<void> _sendOTP(String phone) async {
    try {
      if (phone.isEmpty) {
        _showErrorDialog("يرجى إدخال رقم الهاتف");
        return;
      }

      // التحقق من أن الرقم مكون من 10 أو 11 رقم
      if (phone.length != 10 && phone.length != 11) {
        _showErrorDialog("يرجى إدخال رقم هاتف صحيح مكون من 10 أو 11 رقم");
        return;
      }

      // إذا كان الرقم 11 رقم ويبدأ بصفر، نزيل الصفر
      final processedPhone = normalizePhone(phone);

      // التأكد أن الرقم الآن 10 أرقام
      if (processedPhone.length != 10) {
        _showErrorDialog("رقم الهاتف غير صحيح");
        return;
      }

      // تنسيق الرقم الدولي (964 + الرقم)
      final formattedPhone = '+964$processedPhone';

      final otpCode =
          (100000 + (DateTime.now().millisecondsSinceEpoch % 900000))
              .toString();

      print('🔹 إرسال OTP إلى $formattedPhone: $otpCode');

      final existingUser = await supabase
          .from('users')
          .select()
          .eq('phone', processedPhone)
          .maybeSingle();

      if (_authMode == "register") {
        // تسجيل المستخدم قبل التحقق
        if (existingUser == null) {
          await supabase.from('users').insert({
            'phone': processedPhone,
            'name': _nameController.text,
            // 'age': int.tryParse(_ageController.text) ?? 0,
            'gender': _selectedGender,
            'role': 'user',
            'password': otpCode, // رمز التحقق
            'created_at': DateTime.now().toIso8601String(),
          });
        } else {
          // اذا كان مسجل مسبقاً لا ندع المستخدم يكمل التسجيل
          _showErrorDialog("رقم الهاتف مسجل مسبقاً");
          return;
        }
      } else {
        // login → فقط حدّث رمز التحقق
        if (existingUser != null) {
          await supabase
              .from('users')
              .update({'password': otpCode})
              .eq('phone', processedPhone);
        } else {
          _showErrorDialog("رقم الهاتف غير مسجل");
          return;
        }
      }

      await sendOtpMessage(formattedPhone, otpCode);

      _showSuccessDialog("تم إرسال رمز التحقق إلى $processedPhone");
      _switchToOTP();
    } catch (e) {
      print("⚠️ خطأ أثناء إرسال OTP: $e");
      _showErrorDialog(
        "حدث خطأ أثناء إرسال رمز التحقق.\nتحقق من الاتصال بالإنترنت.",
      );
    }
  }

  Future<void> _verifyOTP() async {
    final phone = normalizePhone(_phoneController.text);
    final code = _otpController.text.trim();

    if (code.isEmpty) {
      _showErrorDialog("يرجى إدخال رمز التحقق");
      return;
    }

    // ▶️ Special test login for Google Play reviewers
    if (phone == "7700000000" && code == "123456") {
      print('🎯 Test login bypass for Play Store review');
      await _onVerificationSuccess();
      return;
    }

    try {
      final user = await supabase
          .from('users')
          .select()
          .eq('phone', phone)
          .maybeSingle();

      if (user == null) {
        _showErrorDialog("المستخدم غير موجود");
        return;
      }

      final savedCode = user['password']?.toString() ?? '';

      if (savedCode == code) {
        print('✅ الرمز صحيح');
        await _onVerificationSuccess();
      } else {
        _showErrorDialog("رمز التحقق غير صحيح");
      }
    } catch (e) {
      _showErrorDialog("حدث خطأ أثناء التحقق: $e");
    }
  }

  Future<void> _onVerificationSuccess() async {
    try {
      final user = await _loginUser();

      if (user == null) {
        // إذا كان المستخدم جديد، نقوم بتسجيله وإرسال معلوماته
        await _registerUser();
        _showSuccessDialog("تم إنشاء حساب جديد بنجاح!");
      } else {
        // إذا كان المستخدم موجود، نقوم بتسجيل الدخول فقط
        await _saveUserData(user);
        _showSuccessDialog("تم تسجيل الدخول بنجاح!");
      }

      // ✅ بعد تسجيل الدخول أو التسجيل
      final prefs = await SharedPreferences.getInstance();
      final userId = prefs.getInt('userId');
      if (userId != null) {
        await _savePlayerIdToSupabase(userId);
      }

      _navigateToHome();
    } catch (e) {
      print('⚠️ خطأ أثناء التحقق النهائي: $e');
      _showErrorDialog("حدث خطأ أثناء تسجيل الدخول.");
    }
  }

  Future<void> _resendCode() async {
    if (_countdownActive) return;

    try {
      setState(() {
        _resendCount++;
        _isLoading = true;
      });

      await _sendOTP(_phoneController.text);
      await _saveResendCount(_resendCount);

      final extraMinutes = _resendCount;
      _countdown = extraMinutes * 60;
      _countdownActive = true;

      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }

        setState(() {
          if (_countdown > 0) {
            _countdown--;
          } else {
            _countdownActive = false;
            timer.cancel();
          }
        });
      });

      print("✅ تم إعادة إرسال الرمز بنجاح. الوقت الجديد: $_countdown ثانية");
    } catch (e) {
      print("⚠️ خطأ أثناء إعادة إرسال الكود: $e");
      _showErrorDialog("حدث خطأ أثناء إعادة إرسال رمز التحقق");
    } finally {
      setState(() => _isLoading = false);
    }
  }

  void _switchToLogin() {
    setState(() {
      _authMode = "login";
      _otpController.clear();
    });
  }

  void _switchToRegister() {
    setState(() {
      _authMode = "register";
      _otpController.clear();
      _selectedGender = null;
    });
  }

  void _switchToOTP() {
    setState(() {
      _authMode = "otp";
      _startCountdown();
    });
  }

  void _navigateToHome() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const Home()),
    );
  }

  Future<void> _registerUser() async {
    try {
      final newUser = {
        'phone': normalizePhone(_phoneController.text),
        'name': _nameController.text,
        // 'age': int.tryParse(_ageController.text) ?? 0,
        // 'gender': _selectedGender ?? '',
        'role': 'user',
        'created_at': DateTime.now().toIso8601String(),
      };

      final response = await supabase.from('users').insert(newUser).select();

      if (response.isNotEmpty) {
        final user = response.first;
        await _saveUserData(user);
        print("✅ تم تسجيل المستخدم الجديد وإرسال معلوماته");
        return;
      }
      throw Exception('فشل في إنشاء الحساب');
    } catch (e) {
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> _loginUser() async {
    try {
      final response = await supabase
          .from('users')
          .select()
          .eq('isActive', "TRUE")
          .eq('phone', normalizePhone(_phoneController.text));

      if (response.isNotEmpty) {
        return response.first;
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  Future<void> _submitForm() async {
    // التحقق من رقم الهاتف أولاً
    String phone = _phoneController.text.trim();

    // إزالة أي مسافات أو أحرف غير رقمية
    phone = phone.replaceAll(RegExp(r'[^\d]'), '');

    // التحقق من أن الرقم يتكون من 10 أو 11 رقم
    if (phone.length != 10 && phone.length != 11) {
      _showErrorDialog("يرجى إدخال رقم هاتف صحيح مكون من 10 أو 11 رقم");
      return;
    }

    // إذا كان الرقم 11 رقم ويبدأ بصفر، نزيل الصفر
    if (phone.length == 11 && phone.startsWith('0')) {
      phone = phone.substring(1);
    }

    // التأكد أن الرقم الآن 10 أرقام
    if (phone.length != 10) {
      _showErrorDialog("رقم الهاتف غير صحيح");
      return;
    }

    // تحديث الـ controller بالقيمة المعدلة (10 أرقام)
    _phoneController.text = phone;

    if (_authMode == "register") {
      if (_phoneController.text.isEmpty || _nameController.text.isEmpty) {
        _showErrorDialog("يرجى ملء جميع الحقول لإتمام عملية التسجيل");
        return;
      }
    }

    if (_authMode == "register" || _authMode == "login") {
      setState(() => _isLoading = true);

      try {
        if (_authMode == "login") {
          final user = await _loginUser();
          if (user == null) {
            _showErrorDialog("رقم الهاتف غير مسجل");
            return;
          }
        } else {
          final existingUser = await _loginUser();
          if (existingUser != null) {
            _showErrorDialog(
              "رقم الهاتف مسجل مسبقاً اذا فقدت الوصول للحساب قم بالاتصال بنا على رقم الدعم +9647706666770",
            );
            return;
          }
        }

        // إرسال OTP بالرقم المعدل
        await _sendOTP(_phoneController.text);
      } catch (e) {
        _showErrorDialog("حدث خطأ: $e");
      } finally {
        setState(() => _isLoading = false);
      }
    } else if (_authMode == "otp") {
      await _verifyOTP();
    }
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error_outline, color: Colors.red),
            SizedBox(width: 8),
            Text("خطأ"),
          ],
        ),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("حسناً"),
          ),
        ],
      ),
    );
  }

  void _showSuccessDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("نجاح"),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("حسناً"),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required String hint,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
    IconData? prefixIcon,
    bool isPhone = false,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.4),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.6)),
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white, fontSize: 16),
        maxLength: isPhone ? 11 : null, // يسمح حتى 11 رقم
        decoration: InputDecoration(
          hintText: isPhone ? "رقم الهاتف" : hint,
          hintStyle: TextStyle(color: Colors.white.withOpacity(0.8)),
          border: InputBorder.none,
          prefixIcon: prefixIcon != null
              ? Icon(prefixIcon, color: Colors.white)
              : null,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
          counterText: "",
          // إضافة نص مساعد لرقم الهاتف
          suffixIcon: isPhone && controller.text.isNotEmpty
              ? Icon(
                  controller.text.length == 10 || controller.text.length == 11
                      ? Icons.check_circle
                      : Icons.error,
                  color:
                      controller.text.length == 10 ||
                          controller.text.length == 11
                      ? Colors.green
                      : Colors.orange,
                )
              : null,
        ),
        onChanged: isPhone
            ? (value) {
                // السماح فقط بالأرقام
                if (value.isNotEmpty && !RegExp(r'^[0-9]*$').hasMatch(value)) {
                  controller.text = value.replaceAll(RegExp(r'[^\d]'), '');
                  controller.selection = TextSelection.fromPosition(
                    TextPosition(offset: controller.text.length),
                  );
                }
                setState(() {}); // إعادة بناء الويدجت لتحديث الأيقونة
              }
            : null,
      ),
    );
  }

  // Widget _buildGenderDropdown() {
  //   return Container(
  //     margin: const EdgeInsets.symmetric(vertical: 8),
  //     decoration: BoxDecoration(
  //       color: Colors.white.withOpacity(0.4),
  //       borderRadius: BorderRadius.circular(12),
  //       border: Border.all(color: Colors.white.withOpacity(0.8)),
  //     ),
  //     child: DropdownButtonFormField<String>(
  //       value: _selectedGender,
  //       decoration: InputDecoration(
  //         hintText: 'اختر الجنس',
  //         hintStyle: TextStyle(color: Colors.white),
  //         border: InputBorder.none,
  //         prefixIcon: Icon(Icons.person_outline, color: Colors.white),
  //         contentPadding: const EdgeInsets.symmetric(horizontal: 16),
  //       ),
  //       dropdownColor: const Color(0xFF0a3b55),
  //       style: const TextStyle(color: Colors.white, fontSize: 16),
  //       icon: Icon(Icons.arrow_drop_down, color: Colors.white),
  //       items: _genders.map((String gender) {
  //         return DropdownMenuItem<String>(value: gender, child: Text(gender));
  //       }).toList(),
  //       onChanged: (String? newValue) {
  //         setState(() {
  //           _selectedGender = newValue;
  //         });
  //       },
  //     ),
  //   );
  // }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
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
          // الصورة
          Positioned(
            top: 100,
            left: 0,
            right: 0,
            child: SizedBox(
              child: Image.asset("assets/images/login.png", fit: BoxFit.cover),
            ),
          ),
          Column(
            children: [
              SizedBox(height: 50),
              // الهيدر
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.arrow_forward_ios, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _authMode == "otp"
                          ? "التحقق"
                          : _authMode == "login"
                          ? "تسجيل الدخول"
                          : "انشاء حساب",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),

              // المحتوى
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(left: 20, right: 20, top: 300),
                  child: Column(
                    children: [
                      // الحقول حسب الوضع
                      if (_authMode == "otp") ...[
                        _buildOTPContent(),
                      ] else if (_authMode == "login") ...[
                        _buildLoginContent(),
                      ] else ...[
                        _buildRegisterContent(),
                      ],

                      const SizedBox(height: 20),

                      // زر الإرسال
                      _buildSubmitButton(),

                      const SizedBox(height: 15),

                      // زر التبديل
                      _buildSwitchButton(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _savePlayerIdToSupabase(int userId) async {
    try {
      final playerId = OneSignal.User.pushSubscription.id;

      print("🎯 Player ID Ready: $playerId");

      if (playerId != null && playerId.isNotEmpty) {
        await supabase
            .from('users')
            .update({'player_id': playerId})
            .eq('id', userId);

        print("🚀 Saved Correctly To Supabase");
      } else {
        print("⚠️ Player ID still null, will retry…");

        // إعادة المحاولة بعد 2 ثانية
        Future.delayed(Duration(seconds: 2), () {
          _savePlayerIdToSupabase(userId);
        });
      }
    } catch (e) {
      print("❌ Error saving player ID: $e");
    }
  }

  Widget _buildOTPContent() {
    return Column(
      children: [
        Text(
          "تم إرسال رمز التحقق إلى",
          style: TextStyle(color: Colors.white.withOpacity(0.8), fontSize: 16),
        ),
        const SizedBox(height: 5),
        Text(
          _phoneController.text.isNotEmpty
              ? _phoneController.text
              : "رقم الهاتف",
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 20),
        _buildTextField(
          hint: "رمز التحقق",
          controller: _otpController,
          keyboardType: TextInputType.number,
          prefixIcon: Icons.lock_outline,
        ),
        const SizedBox(height: 15),
        _buildResendButton(),
      ],
    );
  }

  Widget _buildLoginContent() {
    return Column(
      children: [
        _buildTextField(
          hint: "رقم الهاتف",
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          prefixIcon: Icons.phone,
          isPhone: true,
        ),
      ],
    );
  }

  Widget _buildRegisterContent() {
    return Column(
      children: [
        _buildTextField(
          hint: "رقم الهاتف",
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          prefixIcon: Icons.phone,
          isPhone: true,
        ),
        _buildTextField(
          hint: "الاسم الكامل",
          controller: _nameController,
          prefixIcon: Icons.person_outline,
        ),
        // _buildTextField(
        //   hint: "العمر",
        //   controller: _ageController,
        //   keyboardType: TextInputType.number,
        //   prefixIcon: Icons.cake_rounded,
        // ),
        // _buildGenderDropdown(),
      ],
    );
  }

  Widget _buildResendButton() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        TextButton(
          onPressed: _countdownActive || _isLoading ? null : _resendCode,
          child: Text(
            "إعادة إرسال الرمز",
            style: TextStyle(
              color: _countdownActive || _isLoading
                  ? Colors.white.withOpacity(0.5)
                  : Colors.white,
              fontSize: 14,
            ),
          ),
        ),
        Text(
          "0:${_countdown.toString().padLeft(2, '0')}",
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: GestureDetector(
        onTap: _isLoading ? null : _submitForm,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: MyColors.gradientTwo,
            boxShadow: [MyColors.boxShadow],
            borderRadius: BorderRadius.circular(15),
          ),
          child: _isLoading
              ? Center(
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                )
              : Center(
                  child: Text(
                    _authMode == "otp"
                        ? "تحقق"
                        : _authMode == "login"
                        ? "تسجيل الدخول"
                        : "انشاء حساب",
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildSwitchButton() {
    return TextButton(
      onPressed: _isLoading
          ? null
          : _authMode == "otp"
          ? _switchToLogin
          : _authMode == "login"
          ? _switchToRegister
          : _switchToLogin,
      child: Text(
        _authMode == "otp"
            ? "تبديل الرقم"
            : _authMode == "login"
            ? "انشاء حساب جديد"
            : "لديك حساب؟ تسجيل الدخول",
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}
