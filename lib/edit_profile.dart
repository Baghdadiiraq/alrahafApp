import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:alrahaf/myColors.dart';

class EditAccountPage extends StatefulWidget {
  const EditAccountPage({super.key});

  @override
  State<EditAccountPage> createState() => _EditAccountPageState();
}

class _EditAccountPageState extends State<EditAccountPage> {
  final supabase = Supabase.instance.client;
  final _formKey = GlobalKey<FormState>();

  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  String? _selectedGender;

  bool _loading = true;
  int? _userId;

  final List<String> _genders = ['ذكر', 'أنثى'];

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _userId = prefs.getInt('userId');
      if (_userId == null) return;

      final data = await supabase
          .from('users')
          .select('name, phone, age, gender')
          .eq('id', _userId!)
          .maybeSingle();

      if (data != null) {
        _nameCtrl.text = (data['name'] ?? '').toString();
        _phoneCtrl.text = (data['phone'] ?? '').toString();

        // تحويل العمر إلى نص فقط لو موجود
        final ageValue = data['age'];
        _ageCtrl.text = ageValue != null ? ageValue.toString() : '';

        // تحديد الجنس الافتراضي إن لم يكن محدد
        final genderValue = (data['gender'] ?? '').toString();
        if (_genders.contains(genderValue)) {
          _selectedGender = genderValue;
        } else {
          _selectedGender = null;
        }
      }
    } catch (e) {
      debugPrint('❌ loadUser error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _userId == null) return;
    try {
      await supabase
          .from('users')
          .update({
            'age': int.tryParse(_ageCtrl.text.trim()),
            'gender': _selectedGender,
          })
          .eq('id', _userId!);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث البيانات بنجاح')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      debugPrint('❌ update error: $e');
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('حدث خطأ أثناء التحديث')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: CircularProgressIndicator(color: MyColors.primaryColor),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F7),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        centerTitle: true,
        title: const Text(
          'تعديل الحساب',
          style: TextStyle(
            color: MyColors.textColor,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: MyColors.textColor,
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              // الاسم
              _buildReadOnlyField(_nameCtrl, 'الاسم', 'الاسم الكامل'),
              const SizedBox(height: 18),

              // رقم الهاتف
              _buildReadOnlyField(_phoneCtrl, 'رقم الهاتف', 'رقم الهاتف'),
              const SizedBox(height: 18),

              // العمر
              _buildEditableField(
                controller: _ageCtrl,
                label: 'العمر',
                hint: 'أدخل عمرك',
                type: TextInputType.number,
                validator: (v) {
                  if (v == null || v.isEmpty) return 'يرجى إدخال العمر';
                  if (int.tryParse(v) == null) return 'أدخل رقمًا صحيحًا';
                  return null;
                },
              ),
              const SizedBox(height: 18),

              // الجنس
              Container(
                decoration: _boxDecoration(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedGender,
                  items: _genders
                      .map(
                        (g) => DropdownMenuItem(
                          value: g,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Text(g),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedGender = v),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    labelText: 'الجنس',
                  ),
                  validator: (v) =>
                      v == null || v.isEmpty ? 'يرجى اختيار الجنس' : null,
                ),
              ),
              const SizedBox(height: 35),

              // زر الحفظ
              GestureDetector(
                onTap: _save,
                child: Container(
                  height: 52,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: MyColors.gradientTwo,
                    borderRadius: BorderRadius.circular(26),
                    boxShadow: [MyColors.boxShadow],
                  ),
                  child: const Center(
                    child: Text(
                      'حفظ التغييرات',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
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
  }

  // ويدجت لحقل قراءة فقط (الاسم / الهاتف)
  Widget _buildReadOnlyField(
    TextEditingController controller,
    String label,
    String hint,
  ) {
    return Container(
      decoration: _boxDecoration(),
      child: TextFormField(
        controller: controller,
        readOnly: true,
        textAlign: TextAlign.right,
        decoration: InputDecoration(
          hintText: hint,
          labelText: label,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  // ويدجت لحقل تعديل (العمر مثلاً)
  Widget _buildEditableField({
    required TextEditingController controller,
    required String label,
    required String hint,
    TextInputType? type,
    String? Function(String?)? validator,
  }) {
    return Container(
      decoration: _boxDecoration(),
      child: TextFormField(
        controller: controller,
        textAlign: TextAlign.right,
        keyboardType: type,
        validator: validator,
        decoration: InputDecoration(
          hintText: hint,
          labelText: label,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }

  // تصميم الصندوق الموحد
  BoxDecoration _boxDecoration() {
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: Colors.black12.withOpacity(0.05),
          blurRadius: 4,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }
}
