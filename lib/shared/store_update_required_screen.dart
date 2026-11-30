import 'package:church/core/services/store_access_service.dart';
import 'package:church/core/styles/button_themes.dart';
import 'package:church/core/styles/colors.dart';
import 'package:church/core/styles/themeScaffold.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shown instead of the store (or the store admin dashboard) when the
/// running app build is older than the minimum version required to access
/// the store's class-based product data.
class StoreUpdateRequiredScreen extends StatelessWidget {
  const StoreUpdateRequiredScreen({super.key});

  Future<void> _openStoreListing() async {
    final uri = Uri.parse(StoreAccessService.googlePlayUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ThemedScaffold(
      appBar: AppBar(
        backgroundColor: teal700,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: teal100),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.system_update, size: 72, color: teal100),
              const SizedBox(height: 20),
              Text(
                'يلزم تحديث التطبيق',
                style: TextStyle(
                  color: teal100,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'تم تحديث المعرض بشكل كبير، يرجى تحديث التطبيق للنسخة الأحدث للمتابعة.',
                style: TextStyle(color: teal300, fontSize: 14, height: 1.6),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              ElevatedButton.icon(
                onPressed: _openStoreListing,
                icon: const Icon(Icons.download),
                label: const Text('تحديث الآن'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: readableFilled(teal500),
                  foregroundColor: onColorFor(readableFilled(teal500)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
