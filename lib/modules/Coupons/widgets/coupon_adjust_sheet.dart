import 'package:church/core/blocs/coupons/family_coupons_state.dart';
import 'package:church/core/styles/colors.dart';
import 'package:flutter/material.dart';

/// Bottom-sheet body for adding / deducting coupons. Pure UI: no Firebase.
class CouponAdjustSheet extends StatefulWidget {
  final String title;
  final int? remainingThisWeek;
  final int? balance;
  final Future<List<CouponHistoryEntry>> Function()? loadHistory;
  final void Function(int delta, String reason) onSubmit;

  /// When set, the sheet offers a «تصحيح رقم» switch: a correction is not
  /// counted against the weekly limit.
  final void Function(int delta, String reason)? onCorrection;

  const CouponAdjustSheet({
    super.key,
    required this.title,
    this.remainingThisWeek,
    this.balance,
    required this.loadHistory,
    required this.onSubmit,
    this.onCorrection,
  });

  static const quickAmounts = [5, 10, 20];
  static const reasons = ['القداس', 'مدارس الأحد', 'الألحان', 'درس الكتاب', 'سلوك'];

  @override
  State<CouponAdjustSheet> createState() => _CouponAdjustSheetState();
}

class _CouponAdjustSheetState extends State<CouponAdjustSheet> {
  final _amountCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _deduct = false;
  bool _correction = false;
  String? _chip;
  Future<List<CouponHistoryEntry>>? _history;

  @override
  void initState() {
    super.initState();
    _history = widget.loadHistory?.call();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  int get _amount => int.tryParse(_amountCtrl.text.trim()) ?? 0;

  String get _reason {
    final t = _reasonCtrl.text.trim();
    return t.isNotEmpty ? t : (_chip ?? '');
  }

  String? get _warning {
    final a = _amount;
    if (a <= 0) return null;
    final rem = widget.remainingThisWeek;
    if (!_deduct && !_correction && rem != null && a > rem) {
      return 'وصل للحد الأسبوعي — المتبقي $rem كوبون';
    }
    final bal = widget.balance;
    if (_deduct && bal != null && a > bal) return 'الرصيد لا يكفي للخصم';
    return null;
  }

  bool get _canSave => _amount > 0 && _reason.isNotEmpty && _warning == null;

  void _setAmount(int v) => setState(() => _amountCtrl.text = '$v');

  @override
  Widget build(BuildContext context) {
    final warning = _warning;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'Alexandria',
                    color: Colors.white)),
            const SizedBox(height: 12),
            if (widget.onCorrection != null)
              SwitchListTile(
                key: const Key('coupon_correction_switch'),
                contentPadding: EdgeInsets.zero,
                title: const Text('تصحيح رقم'),
                subtitle: const Text('مش بيتحسب من الحد الأسبوعي'),
                value: _correction,
                onChanged: (v) => setState(() => _correction = v),
              ),
            Row(children: [
              Expanded(child: _toggle('إضافة', !_deduct, () => setState(() => _deduct = false))),
              const SizedBox(width: 8),
              Expanded(child: _toggle('خصم', _deduct, () => setState(() => _deduct = true))),
            ]),
            const SizedBox(height: 12),
            TextField(
              key: const Key('coupon_amount_field'),
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                  labelText: 'عدد الكوبونات', border: OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final q in CouponAdjustSheet.quickAmounts)
                ActionChip(label: Text('$q'), onPressed: () => _setAmount(q)),
            ]),
            if (warning != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(warning,
                    style: const TextStyle(color: Colors.red, fontSize: 13)),
              ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final r in CouponAdjustSheet.reasons)
                ChoiceChip(
                  label: Text(r),
                  selected: _chip == r,
                  onSelected: (_) => setState(() {
                    _chip = r;
                    _reasonCtrl.clear();
                  }),
                ),
            ]),
            const SizedBox(height: 8),
            TextField(
              key: const Key('coupon_reason_field'),
              controller: _reasonCtrl,
              decoration: const InputDecoration(
                  labelText: 'سبب آخر', border: OutlineInputBorder()),
              onChanged: (v) => setState(() {
                if (v.trim().isNotEmpty) _chip = null;
              }),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _canSave
                  ? () {
                      final delta = _deduct ? -_amount : _amount;
                      if (_correction && widget.onCorrection != null) {
                        widget.onCorrection!(delta, 'تصحيح: $_reason');
                      } else {
                        widget.onSubmit(delta, _reason);
                      }
                    }
                  : null,
              child: const Text('حفظ'),
            ),
            if (_history != null) _historySection(),
          ],
        ),
      ),
    );
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  Widget _toggle(String label, bool selected, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? teal600 : teal50,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: selected ? Colors.white : teal800)),
      ),
    );
  }

  Widget _historySection() {
    return FutureBuilder<List<CouponHistoryEntry>>(
      future: _history,
      builder: (context, snap) {
        final items = snap.data ?? const <CouponHistoryEntry>[];
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('آخر الحركات',
                  style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 6),
              if (snap.hasError)
                const Text('تعذر تحميل السجل',
                    style: TextStyle(color: Colors.red, fontSize: 13))
              else if (snap.connectionState != ConnectionState.done)
                const Center(
                    child: Padding(
                  padding: EdgeInsets.all(8),
                  child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2)),
                ))
              else
                for (final e in items)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.reason),
                    subtitle: Text(
                        '${e.adjustedByName} · ${_two(e.createdAt.day)}/${_two(e.createdAt.month)}'),
                    trailing: Text(
                      e.points > 0 ? '+${e.points}' : '${e.points}',
                      textDirection: TextDirection.ltr,
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: e.points >= 0 ? Colors.green[700] : Colors.red),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
