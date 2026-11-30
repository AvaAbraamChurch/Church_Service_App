import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:fluttermoji/fluttermoji.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// Avatar options not offered in the picker (still render on saved avatars).
/// `topType` index 2 is the hijab in fluttermoji's TopType list.
const Map<String, Set<int>> kHiddenAvatarOptions = {
  'topType': {2},
};

class AvatarCustomizerScreen extends StatefulWidget {
  final String userId;
  final String? existingAvatar;

  const AvatarCustomizerScreen({
    super.key,
    required this.userId,
    this.existingAvatar,
  });

  @override
  State<AvatarCustomizerScreen> createState() => _AvatarCustomizerScreenState();
}

class _AvatarCustomizerScreenState extends State<AvatarCustomizerScreen> {
  bool isLoading = true;

  @override
  void initState() {
    super.initState();
    _initializeAvatar();
  }

  // Default Fluttermoji config in JSON format (what Fluttermoji natively uses)
  final fluttermoji = FluttermojiFunctions();

  // Default avatar configuration as JSON string
  static const String _defaultConfig = '{"topType":6,"accessoriesType":1,"hairColor":2,"facialHairType":0,"facialHairColor":2,"clotheType":4,"eyeType":9,"eyebrowType":4,"mouthType":8,"skinColor":1,"clotheColor":8,"style":0,"graphicType":0}';

  Future<void> _initializeAvatar() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // If Firestore already has an avatar for this user (passed in), seed it into
      // Fluttermoji's internal key so the customizer loads it.
      final existing = widget.existingAvatar;
      if (existing != null && existing.trim().isNotEmpty) {
        // Fluttermoji expects JSON string format: {"topType":6,"accessoriesType":3,...}
        await prefs.setString('fluttermojiSelectedOptions', existing);
      } else {
        // No avatar in Firestore → use default configuration
        await prefs.setString('fluttermojiSelectedOptions', _defaultConfig);

      }
    } catch (e) {
      // ignore: avoid_print
      debugPrint('Avatar init error: $e');
      // Even if something goes wrong, ensure the screen becomes interactive
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _saveAvatar() async {
    setState(() => isLoading = true);

    try {
      // Use Fluttermoji's native method to get the avatar config as JSON string
      // This returns format: {"topType":6,"accessoriesType":3,"hairColor":1,...}
      final avatarConfig = await fluttermoji.encodeMySVGtoString();

      if (avatarConfig.isEmpty) {
        throw Exception('لم يتم العثور على بيانات الأفاتار');
      }

      // Verify it's valid JSON
      jsonDecode(avatarConfig); // This will throw if invalid

      // Persist directly to Firestore in JSON format
      await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .set({'avatar': avatarConfig}, SetOptions(merge: true));

      if (mounted) {
        // Show success message
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('تم حفظ الأفاتار بنجاح'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
        // Return configuration back to profile screen for immediate preview
        Navigator.pop(context, avatarConfig);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ في حفظ الأفاتار: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => isLoading = false);
    }
  }

  Future<void> _reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('fluttermojiSelectedOptions', _defaultConfig);
    if (!mounted) return;
    setState(() => isLoading = true);
    // Rebuild the customizer so it re-reads the default options.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (mounted) setState(() => isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFD3A34E);
    const ground = Color(0xFF00222A);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StitchScaffold(
        appBar: const StitchPageHeader(
          title: 'تخصيص الصورة الرمزية',
          subtitle: 'اختار شكلك',
          icon: Icons.face_rounded,
        ),
        bottomNavigationBar: SafeArea(
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            color: const Color(0xF2001A20),
            child: Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('avatar-reset'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.3)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: isLoading ? null : _reset,
                  icon: const Icon(Icons.restart_alt_rounded),
                  label: const Text('إعادة تعيين'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    key: const Key('avatar-save'),
                    style: FilledButton.styleFrom(
                      backgroundColor: gold,
                      foregroundColor: ground,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: isLoading ? null : _saveAvatar,
                    icon: const Icon(Icons.check_circle_rounded),
                    label: const Text(
                      'حفظ التعديلات',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        body: isLoading
            ? const Center(child: CircularProgressIndicator(color: gold))
            : Column(
                children: [
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: gold.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      '● معاينة حية ومباشرة',
                      style: TextStyle(
                        color: gold,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: 190,
                    height: 190,
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF1BE66), Color(0xFFB97C3A)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: gold.withValues(alpha: 0.35),
                          blurRadius: 30,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: FluttermojiCircleAvatar(
                        backgroundColor: const Color(0xFF004D56),
                        radius: 90,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, color: gold),
                        SizedBox(width: 8),
                        Text(
                          'أقسام التخصيص',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0xB3004D56),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(28),
                          topRight: Radius.circular(28),
                        ),
                      ),
                      child: FluttermojiCustomizer(
                        scaffoldWidth: MediaQuery.of(context).size.width,
                        autosave: true,
                        hiddenOptions: kHiddenAvatarOptions,
                        theme: FluttermojiThemeData(
                          boxDecoration: const BoxDecoration(
                            color: Colors.transparent,
                          ),
                          primaryBgColor: const Color(0xFF00313A),
                          secondaryBgColor: const Color(0xFF004D56),
                          selectedTileDecoration: BoxDecoration(
                            color: gold.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: gold, width: 2),
                          ),
                          unselectedTileDecoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.1),
                            ),
                          ),
                          labelTextStyle: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                          iconColor: gold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
