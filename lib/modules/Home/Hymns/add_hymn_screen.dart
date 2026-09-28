import 'package:church/core/models/class_mapping/class_mapping_model.dart';
import 'package:church/core/models/hymn_model.dart';
import 'package:church/core/models/user/user_model.dart';
import 'package:church/core/repositories/users_reopsitory.dart';
import 'package:church/core/services/hymns_service.dart';
import 'package:church/core/services/notification_service.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:church/core/utils/userType_enum.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:church/core/services/cloudinary_upload_service.dart';
import 'package:flutter/material.dart';

class AddHymnScreen extends StatefulWidget {

  final UserModel currentUser;

  const AddHymnScreen({super.key, required this.currentUser});

  @override
  State<AddHymnScreen> createState() => _AddHymnScreenState();
}

class _AddHymnScreenState extends State<AddHymnScreen> {
  final _formKey = GlobalKey<FormState>();
  final HymnsService _hymnsService = HymnsService();
  final CloudinaryUploadService _cloudinary = CloudinaryUploadService();
  bool _uploadingAudio = false;
  bool _uploadingVideo = false;

  // Controllers
  final _titleController = TextEditingController();
  final _arabicTitleController = TextEditingController();
  final _copticTitleController = TextEditingController();
  final _copticArlyricsController = TextEditingController();
  final _arabicLyricsController = TextEditingController();
  final _copticLyricsController = TextEditingController();
  final _audioUrlController = TextEditingController();
  final _videoUrlController = TextEditingController();
  final _orderController = TextEditingController(text: '0');
  final _occasionController = TextEditingController();
  final _descriptionController = TextEditingController();

  List<String> _availableUserClasses = [];
  final Set<String> _selectedUserClasses = {};
  bool _isLoadingClasses = true;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadUserClasses();
  }

  /// Load user classes from Firestore
  Future<void> _loadUserClasses() async {
    try {
      // Get all active class mappings
      final classMappings =
          await ClassMappingService.getActiveClassMappings().first;

      if (mounted) {
        setState(() {
          // Filter and extract class names with numeric classCode only (1, 2, 3, 4, etc.)
          // Exclude compound codes like "1&2", "3&4", etc.
          _availableUserClasses = classMappings
              .where((mapping) {
                // Check if classCode is a single digit or number (no special characters)
                final code = mapping.classCode.trim();
                return RegExp(r'^\d+$').hasMatch(code);
              })
              .map((mapping) => mapping.className)
              .toSet()
              .toList();

          if (_availableUserClasses.isNotEmpty) {
            _availableUserClasses.sort(); // Sort alphabetically
          }

          _isLoadingClasses = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingClasses = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذر تحميل الفصول: $e'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _arabicTitleController.dispose();
    _copticTitleController.dispose();
    _copticArlyricsController.dispose();
    _arabicLyricsController.dispose();
    _copticLyricsController.dispose();
    _audioUrlController.dispose();
    _videoUrlController.dispose();
    _orderController.dispose();
    _occasionController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveHymn() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    if (_selectedUserClasses.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('الرجاء اختيار فصل واحد على الأقل'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final hymn = HymnModel(
        id: '',
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        arabicTitle: _arabicTitleController.text.trim(),
        copticTitle: _copticTitleController.text.trim(),
        copticArlyrics: _copticArlyricsController.text.trim().isEmpty
            ? null
            : _copticArlyricsController.text.trim(),
        arabicLyrics: _arabicLyricsController.text.trim().isEmpty
            ? null
            : _arabicLyricsController.text.trim(),
        copticLyrics: _copticLyricsController.text.trim().isEmpty
            ? null
            : _copticLyricsController.text.trim(),
        audioUrl: _audioUrlController.text.trim().isEmpty
            ? null
            : _audioUrlController.text.trim(),
        videoUrl: _videoUrlController.text.trim().isEmpty
            ? null
            : _videoUrlController.text.trim(),
        occasion: _occasionController.text.trim().isEmpty
            ? null
            : _occasionController.text.trim(),
        userClasses: _selectedUserClasses.toList(),
        order: int.tryParse(_orderController.text) ?? 0,
      );

      final hymnId = await _hymnsService.addHymn(hymn);

      if (hymnId != null && mounted) {

        final classUsers = await UsersRepository().getUsersByClassAndTypeStream(_selectedUserClasses.toList(), [UserType.child.code, UserType.servant.code, UserType.superServant.code, UserType.priest.code]).first;

        final notify = NotificationService();

        await Future.wait(
          classUsers.map(
                (users) => notify.createUserNotification(
                  userId: users.id,
                  title: 'لحن جديد: ${hymn.arabicTitle}',
                  body: 'تم إضافة لحن جديد بعنوان "${hymn.arabicTitle}" إلى التطبيق. تحقق منه الآن!',
                  data: {'hymnId': hymnId},
                  sendPush: true,
                  actionUrl: 'hymnDetails?id=$hymnId',
                )
          ),
        );




        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إضافة اللحن بنجاح'),
            backgroundColor: teal500,
          ),
        );
        Navigator.pop(context, true);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('فشل في إضافة اللحن'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      appBar: AppBar(
        title: const Text(
          'إضافة لحن جديد',
          style: TextStyle(color: Colors.white),
        ),
        centerTitle: true,
        iconTheme: const IconThemeData(color: Colors.white),
        backgroundColor: Colors.transparent,
        actions: [
          if (!_isLoading)
            IconButton(
              onPressed: _saveHymn,
              icon: const Icon(Icons.save),
              tooltip: 'حفظ',
            ),
        ],
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Titles Section
                  _buildSectionHeader('العناوين'),
                  _buildTextField(
                    controller: _arabicTitleController,
                    label: 'العنوان بالعربية',
                    hint: 'أدخل العنوان بالعربية',
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'العنوان بالعربية مطلوب';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _copticTitleController,
                    label: 'العنوان بالقبطية',
                    hint: 'أدخل العنوان بالقبطية',
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _titleController,
                    label: 'العنوان - قبطي معرب (اختياري)',
                    hint: 'أدخل العنوان بالقبطي المعرب',
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _descriptionController,
                    label: 'وصف اللحن (اختياري)',
                    hint: 'نبذة قصيرة عن اللحن ومناسبته',
                    maxLines: 3,
                  ),

                  const SizedBox(height: 32),

                  // Lyrics Section
                  _buildSectionHeader('الكلمات'),
                  _buildTextField(
                    controller: _arabicLyricsController,
                    label: 'الكلمات بالعربية',
                    hint: 'أدخل كلمات اللحن بالعربية',
                    maxLines: 8,
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _copticLyricsController,
                    label: 'الكلمات بالقبطية',
                    hint: 'أدخل كلمات اللحن بالقبطية',
                    maxLines: 8,
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _copticArlyricsController,
                    label: 'الكلمات - قبطي معرب',
                    hint: 'أدخل الكلمات بالقبطي المعرب',
                    maxLines: 8,
                  ),

                  const SizedBox(height: 32),

                  // Media URLs Section
                  _buildSectionHeader('الوسائط'),
                  _buildTextField(
                    controller: _audioUrlController,
                    label: 'رابط الصوت',
                    hint: 'https://example.com/audio.mp3',
                    keyboardType: TextInputType.url,
                  ),
                  _buildUploadButton(isVideo: false, controller: _audioUrlController),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _videoUrlController,
                    label: 'رابط الفيديو',
                    hint: 'https://example.com/video.mp4',
                    keyboardType: TextInputType.url,
                  ),
                  _buildUploadButton(isVideo: true, controller: _videoUrlController),

                  const SizedBox(height: 32),

                  // Occasion and Order Section
                  _buildSectionHeader('التصنيف'),
                  _buildTextField(
                    controller: _occasionController,
                    label: 'المناسبة',
                    hint: 'اكتب المناسبة (مثال: Easter)',
                  ),
                  const SizedBox(height: 16),
                  _buildTextField(
                    controller: _orderController,
                    label: 'الترتيب',
                    hint: '0',
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      if (value != null && value.isNotEmpty) {
                        if (int.tryParse(value) == null) {
                          return 'الرجاء إدخال رقم صحيح';
                        }
                      }
                      return null;
                    },
                  ),

                  const SizedBox(height: 32),

                  // User Classes Section
                  _buildSectionHeader('الفصول المتاحة'),
                  _isLoadingClasses
                      ? Container(
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: teal500.withValues(alpha: 0.3),
                            ),
                          ),
                          child: const Center(
                            child: Column(
                              children: [
                                CircularProgressIndicator(color: teal500),
                                SizedBox(height: 16),
                                Text(
                                  'جاري تحميل الفصول...',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _availableUserClasses.isEmpty
                      ? Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.orange),
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.warning_rounded, color: Colors.orange),
                              SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'لا توجد فصول متاحة',
                                  style: TextStyle(color: Colors.orange),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: _selectedUserClasses.isEmpty
                                  ? Colors.red.withValues(alpha: 0.5)
                                  : teal500.withValues(alpha: 0.3),
                            ),
                          ),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _availableUserClasses.map((userClass) {
                              final isSelected = _selectedUserClasses.contains(
                                userClass,
                              );
                              return FilterChip(
                                label: Text(userClass),
                                selected: isSelected,
                                onSelected: (selected) {
                                  setState(() {
                                    if (selected) {
                                      _selectedUserClasses.add(userClass);
                                    } else {
                                      _selectedUserClasses.remove(userClass);
                                    }
                                  });
                                },
                                selectedColor: teal500.withValues(alpha: 0.3),
                                checkmarkColor: teal700,
                                labelStyle: TextStyle(
                                  color: isSelected ? teal700 : Colors.black87,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                  if (_selectedUserClasses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 8, left: 12),
                      child: Text(
                        'اختر فصلاً واحداً على الأقل',
                        style: TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ),

                  const SizedBox(height: 32),

                  // Save Button
                  ElevatedButton.icon(
                    onPressed: _isLoading ? null : _saveHymn,
                    icon: const Icon(Icons.save),
                    label: Text(_isLoading ? 'جاري الحفظ...' : 'حفظ اللحن'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: teal500,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),

          // Loading overlay
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: const Center(
                child: CircularProgressIndicator(color: teal500),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 24,
            decoration: BoxDecoration(
              color: teal500,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: teal700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndUploadMedia({
    required TextEditingController controller,
    required bool isVideo,
  }) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: isVideo ? FileType.video : FileType.audio,
      );
      final path = result?.files.single.path;
      if (path == null) return;
      setState(() {
        if (isVideo) {
          _uploadingVideo = true;
        } else {
          _uploadingAudio = true;
        }
      });
      final url = await _cloudinary.uploadHymnMedia(File(path));
      if (!mounted) return;
      setState(() => controller.text = url);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isVideo ? 'تم رفع الفيديو' : 'تم رفع الصوت'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('فشل الرفع: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _uploadingAudio = false;
          _uploadingVideo = false;
        });
      }
    }
  }

  Widget _buildUploadButton({
    required bool isVideo,
    required TextEditingController controller,
  }) {
    final busy = isVideo ? _uploadingVideo : _uploadingAudio;
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: OutlinedButton.icon(
          onPressed: busy
              ? null
              : () =>
                  _pickAndUploadMedia(controller: controller, isVideo: isVideo),
          icon: busy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(isVideo ? Icons.video_library : Icons.audiotrack),
          label: Text(
            busy
                ? 'جاري الرفع...'
                : (isVideo ? 'رفع فيديو من الجهاز' : 'رفع صوت من الجهاز'),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.9),
      ),
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
    );
  }
}
