import 'package:church/core/blocs/auth/auth_states.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';

import '../../../core/blocs/auth/auth_cubit.dart';
import '../../../core/constants/strings.dart';
import '../../../core/styles/colors.dart';
import '../../../core/styles/app_dimens.dart';
import '../../../core/styles/themeScaffold.dart';
import '../../../shared/widgets.dart';
import '../../../core/utils/gender_enum.dart';
import '../../../core/utils/userType_enum.dart';
import '../../../core/utils/service_enum.dart';
import '../../../core/services/image_upload_service.dart';
import '../../../core/repositories/classes_repository.dart';
import '../../../core/models/Classes/classes_model.dart';
import '../login/login_screen.dart';
import 'registration_status_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();

  // Controllers
  final _fullNameController = TextEditingController();
  final _usernameController = TextEditingController();
  final _addressController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  // Dropdown selections
  Gender? _gender;
  UserType? _userType;
  Model? _selectedClass;
  ServiceType? _selectedServiceType;
  DateTime? _birthday;

  // Image selection
  File? _selectedImage;
  final ImageUploadService _imageService = ImageUploadService();
  final ClassesRepository _classesRepository = ClassesRepository();

  // Paging
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // Shared field radius so every field / dropdown / button agrees.
  static final BorderRadius _fieldRadius =
      BorderRadius.circular(AppRadius.md);

  @override
  void dispose() {
    _fullNameController.dispose();
    _usernameController.dispose();
    _addressController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _confirmPasswordController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  String? _requiredValidator(String? v) {
    if (v == null || v.trim().isEmpty) return fillAllFields;
    return null;
  }

  String? _emailValidator(String? v) {
    if (v == null || v.trim().isEmpty) return enterEmail;
    final s = v.trim();
    if (!s.contains('@') || !s.contains('.')) return invalidEmail;
    return null;
  }

  String? _phoneValidator(String? v) {
    if (v == null || v.trim().isEmpty) return enterPhone;
    final digits = v.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 8) return enterPhone;
    return null;
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              selectImage,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                fontFamily: 'Alexandria',
              ),
            ),
            const SizedBox(height: 20),
            ListTile(
              leading: Icon(Icons.photo_library, color: teal500),
              title: const Text(
                selectImageFromGallery,
                style: TextStyle(fontFamily: 'Alexandria'),
              ),
              onTap: () async {
                Navigator.pop(context);
                await _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: Icon(Icons.camera_alt, color: teal500),
              title: const Text(
                takePhoto,
                style: TextStyle(fontFamily: 'Alexandria'),
              ),
              onTap: () async {
                Navigator.pop(context);
                await _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectBirthday() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime.now().subtract(const Duration(days: 365 * 10)),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: teal500,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: teal900,
            ),
            dialogTheme: const DialogThemeData(
              backgroundColor: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _birthday = picked;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final File? imageFile;
      if (source == ImageSource.gallery) {
        imageFile = await _imageService.pickImageFromGallery();
      } else {
        imageFile = await _imageService.pickImageFromCamera();
      }

      if (imageFile != null) {
        // Validate file size
        if (!_imageService.validateImageSize(imageFile)) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(imageTooLarge),
                backgroundColor: Colors.red,
              ),
            );
          }
          return;
        }

        setState(() {
          _selectedImage = imageFile;
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(imageSelected),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _onSave(AuthCubit cubit) async {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) return;

    if (_gender == null || _userType == null || _selectedClass == null || _selectedServiceType == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(fillAllFields)),
      );
      return;
    }

    // Validate image is selected
    // if (_selectedImage == null) {
    //   ScaffoldMessenger.of(context).showSnackBar(
    //     SnackBar(content: Text(imageRequired)),
    //   );
    //   return;
    // }

    // Show loading dialog
    if (mounted) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => Center(
          child: Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: teal100,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: teal300.withValues(alpha: 0.3),
                        blurRadius: 15,
                        spreadRadius: 3,
                      ),
                    ],
                  ),
                  child: Center(
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: CircularProgressIndicator(
                        color: teal500,
                        strokeWidth: 3,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _selectedImage != null ? uploadingImage : submittingRegistrationRequest,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: teal900,
                    fontFamily: 'Alexandria',
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  loading,
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.grey[600],
                    fontFamily: 'Alexandria',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    try {
      // Create user account with profile image
      final data = {
        'fullName': _fullNameController.text.trim(),
        'username': _usernameController.text.trim(),
        'gender': _gender!.code, // String code 'M' or 'F'
        'address': _addressController.text.trim(),
        'email': _emailController.text.trim(),
        'phoneNumber': _phoneController.text.trim(),
        'userType': _userType!.code, // String code 'PR', 'SS', 'SV' or 'CH'
        'userClass': _selectedClass!.name ?? '', // Use selected class name
        'serviceType': _selectedServiceType!.key, // Service type key
        if (_birthday != null) 'birthday': _birthday,
      };

      await cubit.signUp(
        _emailController.text.trim(),
        extraData: data,
        profileImage: _selectedImage,
      );
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop(); // Close loading
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$error: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (BuildContext context) => AuthCubit(),
      child: BlocConsumer<AuthCubit, AuthState>(
        builder: (BuildContext context, state) {
          final cubit = AuthCubit.get(context);
          return ThemedScaffold(
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xxl,
                  vertical: AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppSpacing.xl),
                    // Header
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            teal500.withValues(alpha: 0.22),
                            teal700.withValues(alpha: 0.10),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: AppRadius.card,
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            register,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 30,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'Alexandria',
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            'املأ البيانات لإنشاء حسابك',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 15,
                              fontFamily: 'Alexandria',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),

                    // Step indicator
                    _buildStepIndicator(),
                    const SizedBox(height: AppSpacing.xxl),

                    // Form with horizontal paging
                    Expanded(
                      child: Form(
                        key: _formKey,
                        child: PageView(
                          controller: _pageController,
                          onPageChanged: (i) => setState(() => _currentPage = i),
                          children: [
                            _buildPersonalInfoPage(),
                            _buildAccountInfoPage(),
                            _buildChurchInfoPage(),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // Navigation buttons
                    Row(
                      children: [
                        if (_currentPage > 0)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                _pageController.previousPage(
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                );
                              },
                              icon: const Icon(Icons.arrow_back_rounded),
                              label: Text(back),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                side: const BorderSide(color: Colors.white, width: 2),
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                  borderRadius: _fieldRadius,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Alexandria',
                                ),
                              ),
                            ),
                          ),
                        if (_currentPage > 0)
                          const SizedBox(width: AppSpacing.md),
                        Expanded(
                          flex: _currentPage > 0 ? 2 : 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [teal300, teal500],
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                              ),
                              borderRadius: AppRadius.card,
                              boxShadow: AppElevation.glow(teal500),
                            ),
                            child: ElevatedButton(
                              onPressed: () {
                                if (_currentPage < 2) {
                                  _pageController.nextPage(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeInOut,
                                  );
                                } else {
                                  _onSave(cubit);
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.transparent,
                                shadowColor: Colors.transparent,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 16),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: AppRadius.card,
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  fontFamily: 'Alexandria',
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(_currentPage < 2 ? next : save),
                                  const SizedBox(width: AppSpacing.sm),
                                  Icon(
                                    _currentPage < 2 ? Icons.arrow_forward_rounded : Icons.check_rounded,
                                    size: 24,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: AppSpacing.lg),

                    // Login redirect
                    Center(
                      child: TextButton(
                        onPressed: () {
                          Navigator.pushReplacement(
                            context,
                            MaterialPageRoute(builder: (_) => LoginScreen()),
                          );
                        },
                        child: Text(
                          alreadyHaveAccount,
                          style: const TextStyle(
                            color: AppColors.accent,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Alexandria',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
        listener: (BuildContext context, state) {
          if (state is AuthLoading) {
            showDialog(
              context: context,
              barrierDismissible: false,
              builder: (_) => Center(
                child: Dialog(
                  backgroundColor: Colors.transparent,
                  child: Container(
                    padding: const EdgeInsets.all(32),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: teal100,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: teal300.withValues(alpha: 0.3),
                                blurRadius: 15,
                                spreadRadius: 3,
                              ),
                            ],
                          ),
                          child: Center(
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: CircularProgressIndicator(
                                color: teal500,
                                strokeWidth: 3,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          submittingRegistrationRequest,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: teal900,
                            fontFamily: 'Alexandria',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          } else {
            Navigator.of(context, rootNavigator: true).pop(); // Close loading dialog if open
          }

          if (state is AuthFailure) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(state.error),
                backgroundColor: Colors.red,
                duration: Duration(seconds: 4),
              ),
            );
          } else if (state is AuthRegistrationRequestSubmitted) {
            // Navigate to registration status screen
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(registrationRequestSubmitted),
                backgroundColor: Colors.green,
                duration: Duration(seconds: 3),
              ),
            );
            navigateAndFinish(
              context,
              RegistrationStatusScreen(
                requestId: state.requestId,
                email: state.email,
              ),
            );
          } else if (state is AuthSuccess) {
            // This shouldn't happen with the new flow, but keep for backwards compatibility
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(registrationSuccessful)),
            );
            navigateAndFinish(context, LoginScreen());
          }
        },
      ),
    );
  }

  // Step indicator — the progress moment carries the gold accent.
  Widget _buildStepIndicator() {
    return Row(
      children: List.generate(3, (index) {
        final isActive = index <= _currentPage;
        final isCompleted = index < _currentPage;

        return Expanded(
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? AppColors.accent
                        : isActive
                            ? AppColors.accent.withValues(alpha: 0.35)
                            : Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: isActive
                      ? const LinearGradient(
                          colors: [AppColors.accent, AppColors.accentDark],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        )
                      : null,
                  color: isActive ? null : Colors.white.withValues(alpha: 0.2),
                  boxShadow: isActive
                      ? [
                          BoxShadow(
                            color: AppColors.accent.withValues(alpha: 0.4),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
                child: Center(
                  child: isCompleted
                      ? const Icon(Icons.check_rounded, color: Colors.white, size: 20)
                      : Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: isActive ? Colors.white : Colors.white.withValues(alpha: 0.5),
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            fontFamily: 'Alexandria',
                          ),
                        ),
                ),
              ),
              if (index < 2) const SizedBox(width: AppSpacing.sm),
            ],
          ),
        );
      }),
    );
  }

  // Page 1: Personal Information
  Widget _buildPersonalInfoPage() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pageTitle('المعلومات الشخصية', 'أدخل بياناتك الشخصية الأساسية'),
          const SizedBox(height: AppSpacing.xxl),

          // Profile Image Selection
          Center(
            child: GestureDetector(
              onTap: _showImageSourceDialog,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: _selectedImage != null
                      ? null
                      : LinearGradient(
                          colors: [
                            teal500.withValues(alpha: 0.3),
                            teal700.withValues(alpha: 0.2),
                          ],
                        ),
                  border: Border.all(
                    color: AppColors.accent,
                    width: 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: teal500.withValues(alpha: 0.3),
                      blurRadius: 20,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: _selectedImage != null
                    ? ClipOval(
                        child: Image.file(
                          _selectedImage!,
                          fit: BoxFit.cover,
                          width: 130,
                          height: 130,
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_rounded,
                            size: 44,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            selectImage,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 14,
                              fontFamily: 'Alexandria',
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '(اختياري)',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.7),
                              fontSize: 12,
                              fontFamily: 'Alexandria',
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Center(
            child: Text(
              'الحد الأقصى 2 ميجابايت',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 12,
                fontFamily: 'Alexandria',
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xxxl),

          _buildModernTextField(
            controller: _fullNameController,
            label: fullName,
            icon: Icons.person_rounded,
            validator: _requiredValidator,
          ),
          const SizedBox(height: AppSpacing.xl),

          _buildModernTextField(
            controller: _usernameController,
            label: username,
            icon: Icons.account_circle_rounded,
            validator: _requiredValidator,
          ),
          const SizedBox(height: AppSpacing.xl),

          _buildModernGenderDropdown(),
          const SizedBox(height: AppSpacing.xl),

          _buildModernTextField(
            controller: _addressController,
            label: address,
            icon: Icons.location_on_rounded,
            validator: _requiredValidator,
          ),
          const SizedBox(height: AppSpacing.xl),

          _buildBirthdayField(),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  // Page 2: Account Information
  Widget _buildAccountInfoPage() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pageTitle('معلومات الحساب', 'أدخل بيانات تسجيل الدخول الخاصة بك'),
          const SizedBox(height: AppSpacing.xxxl),

          _buildModernTextField(
            controller: _emailController,
            label: email,
            icon: Icons.email_rounded,
            keyboardType: TextInputType.emailAddress,
            validator: _emailValidator,
          ),
          const SizedBox(height: AppSpacing.xl),

          _buildModernTextField(
            controller: _phoneController,
            label: phone,
            icon: Icons.phone_rounded,
            keyboardType: TextInputType.phone,
            validator: _phoneValidator,
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  // Page 3: Church Information
  Widget _buildChurchInfoPage() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pageTitle('معلومات الكنيسة', 'أدخل معلومات خدمتك في الكنيسة'),
          const SizedBox(height: AppSpacing.xxxl),

          _buildModernUserTypeDropdown(),

          const SizedBox(height: AppSpacing.xl),
          // Service Type Dropdown
          _buildServiceTypeDropdown(),

          const SizedBox(height: AppSpacing.xl),

          // Classes Dropdown from Database
          StreamBuilder<List<Model>>(
            stream: _classesRepository.getAllClasses(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.10),
                    borderRadius: _fieldRadius,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.15),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: teal100,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      const Text(
                        'جاري تحميل الأسر...',
                        style: TextStyle(
                          color: Colors.white,
                          fontFamily: 'Alexandria',
                          fontSize: 16,
                        ),
                      ),
                    ],
                  ),
                );
              }

              if (snapshot.hasError) {
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: red500.withValues(alpha: 0.2),
                    borderRadius: _fieldRadius,
                    border: Border.all(color: red500, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: red500, size: 24),
                      const SizedBox(width: AppSpacing.md),
                      const Expanded(
                        child: Text(
                          'خطأ في تحميل الأسر',
                          style: TextStyle(
                            color: Colors.white,
                            fontFamily: 'Alexandria',
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              final classes = snapshot.data ?? [];

              if (classes.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.2),
                    borderRadius: _fieldRadius,
                    border: Border.all(color: Colors.orange, width: 2),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_rounded, color: Colors.orange, size: 24),
                      const SizedBox(width: AppSpacing.md),
                      const Expanded(
                        child: Text(
                          'لا توجد أسر متاحة حالياً',
                          style: TextStyle(
                            color: Colors.white,
                            fontFamily: 'Alexandria',
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }

              return DropdownButtonFormField<Model>(
                value: _selectedClass,
                decoration: _fieldInputDecoration(
                  label: selectClassroom,
                  icon: Icons.group_rounded,
                  asHint: true,
                ),
                dropdownColor: AppColors.primaryDeep,
                borderRadius: _fieldRadius,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontFamily: 'Alexandria',
                ),
                icon: const Icon(Icons.arrow_drop_down_rounded,
                    color: Colors.white, size: 28),
                items: classes.map((classItem) {
                  return DropdownMenuItem<Model>(
                    value: classItem,
                    child: Text(
                      classItem.name ?? '',
                      style: const TextStyle(
                        fontFamily: 'Alexandria',
                        color: Colors.white,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (Model? value) {
                  setState(() => _selectedClass = value);
                },
                validator: (value) {
                  if (value == null) {
                    return 'الرجاء اختيار الأسرة';
                  }
                  return null;
                },
              );
            },
          ),
          const SizedBox(height: AppSpacing.xxl),

          // Info card
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.accent.withValues(alpha: 0.12),
              borderRadius: _fieldRadius,
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_rounded,
                  color: AppColors.accent,
                  size: 24,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    'تأكد من اختيار الأسرة الصحيحة التي تنتمي إليها',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 13,
                      fontFamily: 'Alexandria',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Section title shared across the three pages.
  Widget _pageTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 24,
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(AppRadius.pill),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
                fontFamily: 'Alexandria',
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Padding(
          padding: const EdgeInsets.only(right: AppSpacing.md),
          child: Text(
            subtitle,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 14,
              fontFamily: 'Alexandria',
            ),
          ),
        ),
      ],
    );
  }

  // One InputDecoration for every field and dropdown — the glass treatment.
  InputDecoration _fieldInputDecoration({
    required String label,
    IconData? icon,
    bool asHint = false,
  }) {
    return InputDecoration(
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.10),
      labelText: asHint ? null : label,
      hintText: asHint ? label : null,
      labelStyle: TextStyle(
        color: Colors.white.withValues(alpha: 0.85),
        fontFamily: 'Alexandria',
        fontSize: 15,
      ),
      hintStyle: TextStyle(
        color: Colors.white.withValues(alpha: 0.7),
        fontFamily: 'Alexandria',
        fontSize: 15,
      ),
      floatingLabelStyle: const TextStyle(
        color: Colors.white,
        fontFamily: 'Alexandria',
        fontWeight: FontWeight.bold,
      ),
      prefixIcon: icon != null ? Icon(icon, color: teal100, size: 22) : null,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xl,
        vertical: 18,
      ),
      border: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: const BorderSide(color: teal400, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: const BorderSide(color: red500, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: _fieldRadius,
        borderSide: const BorderSide(color: red500, width: 2),
      ),
      errorStyle: const TextStyle(
        color: red300,
        fontSize: 12,
        fontFamily: 'Alexandria',
      ),
    );
  }

  // Unified glass text field.
  Widget _buildModernTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? Function(String?)? validator,
    TextInputType? keyboardType,
    bool isPassword = false,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: isPassword,
      textAlign: TextAlign.right,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontFamily: 'Alexandria',
        fontWeight: FontWeight.w500,
      ),
      decoration: _fieldInputDecoration(label: label, icon: icon),
      validator: validator,
    );
  }

  // Unified glass gender dropdown.
  Widget _buildModernGenderDropdown() {
    return DropdownButtonFormField<Gender>(
      value: _gender,
      decoration: _fieldInputDecoration(
        label: gender,
        icon: Icons.wc_rounded,
        asHint: true,
      ),
      dropdownColor: AppColors.primaryDeep,
      borderRadius: _fieldRadius,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontFamily: 'Alexandria',
      ),
      icon: const Icon(Icons.arrow_drop_down_rounded,
          color: Colors.white, size: 28),
      items: const [
        DropdownMenuItem(
          value: Gender.male,
          child: Text(
            male,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
        DropdownMenuItem(
          value: Gender.female,
          child: Text(
            female,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
      ],
      onChanged: (Gender? value) {
        setState(() => _gender = value);
      },
      validator: (value) {
        if (value == null) {
          return 'الرجاء اختيار الجنس';
        }
        return null;
      },
    );
  }

  // Birthday field with date picker — glass treatment.
  Widget _buildBirthdayField() {
    return GestureDetector(
      onTap: _selectBirthday,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.10),
          borderRadius: _fieldRadius,
          border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: 18,
        ),
        child: Row(
          children: [
            Icon(
              Icons.cake_rounded,
              color: teal100,
              size: 24,
            ),
            const SizedBox(width: AppSpacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'تاريخ الميلاد',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontFamily: 'Alexandria',
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    _birthday != null
                        ? '${_birthday!.day}/${_birthday!.month}/${_birthday!.year}'
                        : 'اضغط لاختيار تاريخ الميلاد',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontFamily: 'Alexandria',
                      fontWeight: _birthday != null ? FontWeight.w500 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.calendar_today_rounded,
              color: Colors.white.withValues(alpha: 0.7),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  // Unified glass user-type dropdown.
  Widget _buildModernUserTypeDropdown() {
    return DropdownButtonFormField<UserType>(
      value: _userType,
      decoration: _fieldInputDecoration(
        label: userType,
        icon: Icons.badge_rounded,
        asHint: true,
      ),
      dropdownColor: AppColors.primaryDeep,
      borderRadius: _fieldRadius,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontFamily: 'Alexandria',
      ),
      icon: const Icon(Icons.arrow_drop_down_rounded,
          color: Colors.white, size: 28),
      items: const [
        DropdownMenuItem(
          value: UserType.priest,
          child: Text(
            priest,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
        DropdownMenuItem(
          value: UserType.superServant,
          child: Text(
            superServant,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
        DropdownMenuItem(
          value: UserType.servant,
          child: Text(
            servant,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
        DropdownMenuItem(
          value: UserType.child,
          child: Text(
            child,
            style: TextStyle(fontFamily: 'Alexandria', color: Colors.white),
          ),
        ),
      ],
      onChanged: (UserType? value) {
        setState(() => _userType = value);
      },
      validator: (value) {
        if (value == null) {
          return 'الرجاء اختيار نوع المستخدم';
        }
        return null;
      },
    );
  }

  // Unified glass service-type dropdown.
  Widget _buildServiceTypeDropdown() {
    return DropdownButtonFormField<ServiceType>(
      value: _selectedServiceType,
      decoration: _fieldInputDecoration(
        label: 'الخدمة',
        icon: Icons.calendar_view_week_rounded,
        asHint: true,
      ),
      dropdownColor: AppColors.primaryDeep,
      borderRadius: _fieldRadius,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 16,
        fontFamily: 'Alexandria',
      ),
      icon: const Icon(Icons.arrow_drop_down_rounded,
          color: Colors.white, size: 28),
      items: ServiceType.values.map((service) {
        return DropdownMenuItem<ServiceType>(
          value: service,
          child: Text(
            service.displayName,
            style: const TextStyle(
                fontFamily: 'Alexandria', color: Colors.white),
          ),
        );
      }).toList(),
      onChanged: (ServiceType? value) {
        setState(() => _selectedServiceType = value);
      },
      validator: (value) {
        if (value == null) {
          return 'الرجاء اختيار نوع الخدمة';
        }
        return null;
      },
    );
  }
}
