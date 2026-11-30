import 'package:church/modules/Home/stitch_widgets.dart';
import 'package:flutter/material.dart';

/// Optional image for a notification on the send screen: an add button,
/// an upload spinner, or a preview with «تغيير» / «حذف».
class NotificationImagePicker extends StatelessWidget {
  /// Uploaded image URL, or null when none is attached.
  final String? imageUrl;
  final bool uploading;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onRemove;

  const NotificationImagePicker({
    super.key,
    required this.imageUrl,
    required this.uploading,
    required this.onPick,
    required this.onRemove,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    if (uploading) {
      return _frame(
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Stitch.gold,
              ),
            ),
            SizedBox(width: 10),
            Text('جارٍ رفع الصورة…', style: TextStyle(color: Stitch.inkMuted)),
          ],
        ),
      );
    }
    final url = imageUrl;
    if (url == null) {
      return OutlinedButton.icon(
        onPressed: enabled ? onPick : null,
        icon: const Icon(Icons.add_photo_alternate_rounded),
        label: const Text('إضافة صورة (اختياري)'),
        style: OutlinedButton.styleFrom(
          foregroundColor: Stitch.gold,
          side: BorderSide(color: Stitch.gold.withValues(alpha: 0.5)),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          key: const Key('notif-image-preview'),
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: 2,
            child: Image.network(
              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                color: Colors.white.withValues(alpha: 0.06),
                child: const Icon(
                  Icons.image_not_supported_rounded,
                  color: Stitch.inkMuted,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton.icon(
              onPressed: enabled ? onPick : null,
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text('تغيير'),
              style: TextButton.styleFrom(foregroundColor: Stitch.aqua),
            ),
            TextButton.icon(
              onPressed: enabled ? onRemove : null,
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('حذف'),
              style: TextButton.styleFrom(foregroundColor: Colors.red[200]),
            ),
          ],
        ),
      ],
    );
  }

  Widget _frame({required Widget child}) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
    ),
    child: child,
  );
}
