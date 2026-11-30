import 'package:flutter/material.dart';

class StitchNavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int badge;
  const StitchNavItem(this.icon, this.activeIcon, this.label, {this.badge = 0});
}

/// Stitch bottom bar: dark glass, icon + label per tab, the active tab in
/// gold, and the home tab ([centerIndex]) as a raised gold button.
class StitchBottomNav extends StatelessWidget {
  final List<StitchNavItem> items;
  final int current;
  final int centerIndex;
  final ValueChanged<int> onTap;

  const StitchBottomNav({
    super.key,
    required this.items,
    required this.current,
    required this.onTap,
    this.centerIndex = 2,
  });

  static const _gold = Color(0xFFD3A34E);
  static const _muted = Color(0x99E6FAF6);

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xF2001A20),
        border: Border(
          top: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16)],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          // Always left→right, matching HomeLayout's pages (PageView with
          // reverse: true under the app's RTL locale).
          child: Row(
            textDirection: TextDirection.ltr,
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(child: i == centerIndex ? _center(i) : _tab(i)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(Widget child, int n) => n <= 0
      ? child
      : Badge(
          label: Text(n > 99 ? '99+' : '$n'),
          backgroundColor: const Color(0xFFE63946),
          child: child,
        );

  Widget _tab(int i) {
    final it = items[i];
    final active = i == current;
    return InkResponse(
      key: Key('nav-$i'),
      onTap: () => onTap(i),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            decoration: BoxDecoration(
              color: active
                  ? _gold.withValues(alpha: 0.18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: _badge(
              Icon(
                active ? it.activeIcon : it.icon,
                color: active ? _gold : _muted,
                size: 24,
              ),
              it.badge,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            it.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: active ? _gold : _muted,
              fontSize: 11,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _center(int i) {
    final it = items[i];
    final active = i == current;
    return GestureDetector(
      key: Key('nav-$i'),
      onTap: () => onTap(i),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: active
                    ? const [Color(0xFFF1BE66), Color(0xFFB97C3A)]
                    : const [Color(0xFF009CA6), Color(0xFF00727A)],
              ),
              boxShadow: [
                BoxShadow(
                  color: (active ? _gold : const Color(0xFF009CA6)).withValues(
                    alpha: 0.45,
                  ),
                  blurRadius: 14,
                ),
              ],
            ),
            child: Icon(
              active ? it.activeIcon : it.icon,
              color: active ? const Color(0xFF003844) : Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            it.label,
            style: TextStyle(
              color: active ? _gold : _muted,
              fontSize: 11,
              fontWeight: active ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
