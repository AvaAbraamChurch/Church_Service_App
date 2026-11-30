import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../../core/styles/app_dimens.dart';
import '../../../core/styles/colors.dart';

/// Shared frame for every «نجم الميلاد» screen: the app's textured background,
/// the same teal app bar the Bible section uses, RTL, and a local theme that
/// keeps buttons, switches, fields and list tiles readable on the dark ground.
class NogmScaffold extends StatelessWidget {
  final String title;
  final Widget body;
  final PreferredSizeWidget? bottom;
  final List<Widget>? actions;

  /// Small live-status line under the title (Stitch top bar).
  final String? subtitle;

  /// Puts the whole [body] on one dark rounded plate (for screens that are
  /// plain text/lists rather than a stack of cards).
  final bool plated;

  const NogmScaffold({
    super.key,
    required this.title,
    required this.body,
    this.bottom,
    this.actions,
    this.subtitle,
    this.plated = false,
  });

  static ThemeData themeOf(BuildContext context) {
    final base = Theme.of(context);
    final text = base.textTheme.apply(
      bodyColor: AppColors.textOnDark,
      displayColor: AppColors.textOnDark,
    );
    const radius = BorderRadius.all(Radius.circular(12));
    return base.copyWith(
      textTheme: text,
      iconTheme: const IconThemeData(color: AppColors.textOnDark),
      dividerColor: AppColors.border,
      cardTheme: CardThemeData(
        color: const Color(0x14FFFFFF),
        surfaceTintColor: Colors.transparent,
        shadowColor: const Color(0x59003844),
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0x26FFFFFF)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.accent),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.primaryDeep,
          disabledBackgroundColor: AppColors.surfaceMuted,
          disabledForegroundColor: AppColors.textOnDarkFaint,
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textOnDark,
          side: const BorderSide(color: AppColors.borderStrong),
          shape: const RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.textOnDarkMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.primary
              : AppColors.surfaceMuted,
        ),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.08),
        labelStyle: const TextStyle(color: AppColors.textOnDarkMuted),
        hintStyle: const TextStyle(color: AppColors.textOnDarkFaint),
        border: const OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.borderStrong),
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.borderStrong),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: AppColors.accent, width: 2),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        textColor: AppColors.textOnDark,
        iconColor: AppColors.accent,
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.primary,
        labelStyle: const TextStyle(color: AppColors.textOnDark),
        side: const BorderSide(color: AppColors.borderStrong),
        checkmarkColor: AppColors.textOnDark,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: teal800,
        titleTextStyle: TextStyle(
          color: AppColors.textOnDark,
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
        contentTextStyle: TextStyle(color: AppColors.textOnDarkMuted),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppColors.accent,
        unselectedLabelColor: AppColors.textOnDarkMuted,
        indicatorColor: AppColors.accent,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppColors.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Same deep-teal gradient + faint pattern as the app drawer.
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [teal900, teal700, teal500],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 0.55,
                child: Image.asset(
                  'assets/images/christmas_bg.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Image.asset(
                    'assets/images/bg.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(
                toolbarHeight: 64,
                centerTitle: false,
                leading: Navigator.canPop(context)
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: Material(
                          color: Colors.white.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            key: const Key('nogm-back'),
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.maybePop(context),
                            child: const Icon(
                              Icons.arrow_forward_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      )
                    : null,
                title: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title),
                    if (subtitle != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            decoration: const BoxDecoration(
                              color: Color(0xFF6FCF97),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Text(
                            subtitle!,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.normal,
                              color: AppColors.textOnDarkMuted,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                titleTextStyle: const TextStyle(
                  fontFamily: 'Alexandria',
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
                iconTheme: const IconThemeData(color: Colors.white),
                actionsIconTheme: const IconThemeData(color: Colors.white),
                backgroundColor: const Color(0xCC00222A),
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                foregroundColor: Colors.white,
                actions: actions,
                bottom: bottom,
              ),
              body: Theme(
                data: themeOf(context),
                child: plated
                    ? Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: NogmPlate(child: body),
                      )
                    : body,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Glass tile decoration shared with the app drawer's menu items.
const BoxDecoration nogmTileDecoration = BoxDecoration(
  borderRadius: BorderRadius.all(Radius.circular(20)),
  gradient: LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0x1AFFFFFF), Color(0x0DFFFFFF)],
  ),
  border: Border.fromBorderSide(BorderSide(color: Color(0x26FFFFFF))),
  boxShadow: [
    BoxShadow(color: Color(0x59003844), blurRadius: 32, offset: Offset(0, 8)),
  ],
);

/// Glass plate for content that sits straight on the gradient.
class NogmPlate extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  const NogmPlate({super.key, required this.child, this.padding});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: nogmTileDecoration,
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

/// Drawer-style gradient icon square.
class NogmIconBox extends StatelessWidget {
  final IconData icon;
  final List<Color> gradient;
  const NogmIconBox({super.key, required this.icon, required this.gradient});

  @override
  Widget build(BuildContext context) => Container(
    width: 50,
    height: 50,
    decoration: BoxDecoration(
      gradient: LinearGradient(colors: gradient),
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: gradient[0].withValues(alpha: 0.3),
          blurRadius: 8,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: 24),
  );
}

/// `showDialog` that keeps the «نجم الميلاد» look (dialogs open above the
/// screen's theme, so they need it re-applied).
Future<T?> showNogmDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final theme = NogmScaffold.themeOf(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Theme(
        data: theme,
        child: Builder(builder: builder),
      ),
    ),
  );
}

BoxDecoration _glass({double fill = 0.10, Color? border}) => BoxDecoration(
  color: Colors.white.withValues(alpha: fill),
  borderRadius: BorderRadius.circular(20),
  border: Border.all(color: border ?? Colors.white.withValues(alpha: 0.22)),
);

/// Frosted-glass container (blur + translucent fill + hairline border).
class NogmGlass extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const NogmGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(4),
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Container(padding: padding, decoration: _glass(), child: child),
    ),
  );
}

/// Glassy TabBar — use inside a DefaultTabController.
class NogmGlassTabBar extends StatelessWidget {
  final List<Widget> tabs;
  const NogmGlassTabBar({super.key, required this.tabs});

  @override
  Widget build(BuildContext context) => NogmGlass(
    child: TabBar(
      tabs: tabs,
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.9)),
      ),
      labelColor: Colors.white,
      unselectedLabelColor: AppColors.textOnDarkMuted,
      labelStyle: const TextStyle(fontWeight: FontWeight.bold),
      overlayColor: WidgetStateProperty.all(Colors.transparent),
    ),
  );
}

/// Glassy segmented switch for in-page tabs.
class NogmGlassSegments extends StatelessWidget {
  final List<({Key key, String label})> items;
  final int selected;
  final ValueChanged<int> onChanged;
  const NogmGlassSegments({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => NogmGlass(
    child: Row(
      children: [
        for (var i = 0; i < items.length; i++)
          Expanded(
            child: GestureDetector(
              key: items[i].key,
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 12),
                alignment: Alignment.center,
                decoration: i == selected
                    ? BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.accent.withValues(alpha: 0.9),
                        ),
                      )
                    : const BoxDecoration(),
                child: Text(
                  items[i].label,
                  style: TextStyle(
                    fontWeight: i == selected
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: i == selected
                        ? Colors.white
                        : AppColors.textOnDarkMuted,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

const List<Color> nogmGold = [Color(0xFFD3A34E), Color(0xFFB97C3A)];
const List<Color> nogmTeal = [Color(0xFF009CA6), Color(0xFF004D56)];
const List<Color> nogmMint = [Color(0xFF6FCF97), Color(0xFF009CA6)];
const List<Color> nogmRed = [Color(0xFFE63946), Color(0xFF93000A)];

/// Glass section card with the Stitch header: gradient icon square on the
/// right, title + subtitle, optional trailing action on the left.
class NogmSection extends StatelessWidget {
  final IconData icon;
  final List<Color> gradient;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;
  final bool featured;

  const NogmSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.gradient = nogmTeal,
    this.subtitle,
    this.trailing,
    this.featured = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xB3004D56),
        borderRadius: BorderRadius.circular(16),
        border: featured
            ? Border.all(color: AppColors.accent.withValues(alpha: 0.4))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: gradient[0].withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: gradient[0], size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textOnDark,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textOnDarkMuted,
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}

/// Gradient call-to-action button (gold for milestones, red for payouts).
class NogmGradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final List<Color> gradient;
  final IconData? icon;

  const NogmGradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.gradient = nogmGold,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final dark = gradient == nogmGold;
    final fg = dark ? AppColors.primaryDeep : Colors.white;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: gradient,
          ),
          boxShadow: [
            BoxShadow(
              color: gradient[0].withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onPressed,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, color: fg),
                    const SizedBox(width: 8),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rounded status label (نشط / مجدول / مباشر / مسودة …).
class NogmStatusChip extends StatelessWidget {
  final String label;
  final Color color;
  const NogmStatusChip(this.label, {super.key, this.color = AppColors.primary});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.2),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: color == AppColors.primary ? const Color(0xFF7FE6EC) : color,
        fontSize: 11,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

/// Small tinted "+ إضافة …" pill that sits in a section header.
class NogmAddPill extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final bool gold;
  const NogmAddPill({
    super.key,
    required this.label,
    required this.onTap,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = gold ? const Color(0xFFD3A34E) : const Color(0xFF7FE6EC);
    return Material(
      color: c.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.add, size: 16, color: c),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: c,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// List row used inside sections: icon chip, title/subtitle, optional status
/// chip and trailing actions (Stitch "ألحان التقييم" / "سهرات" rows).
class NogmRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? subtitle;
  final Widget? status;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final bool dim;

  const NogmRow({
    super.key,
    required this.icon,
    required this.title,
    this.iconColor = const Color(0xFF7FE6EC),
    this.subtitle,
    this.status,
    this.actions = const [],
    this.onTap,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Opacity(
        opacity: dim ? 0.6 : 1,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.textOnDark,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            ?status,
            ...actions,
          ],
        ),
      ),
    ),
  );
}

/// Small square icon button (edit / delete / remind) for [NogmRow.actions].
class NogmMiniButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final Color color;
  const NogmMiniButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color = AppColors.textOnDarkMuted,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 6),
    child: Material(
      color: Colors.white.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip ?? '',
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    ),
  );
}

/// Label + big value tile (النجوم المطلوبة / أقصى رصيد متاح).
class NogmStatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const NogmStatTile({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.color = const Color(0xFFD3A34E),
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 18, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: AppColors.textOnDarkMuted,
                  fontSize: 11,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: AppColors.textOnDark,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Red caution box ("هذا الإجراء نهائي…").
class NogmWarningBox extends StatelessWidget {
  final String text;
  const NogmWarningBox(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF93000A).withValues(alpha: 0.3),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFE63946).withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.warning_amber_rounded,
          size: 18,
          color: Color(0xFFFFB4AB),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(color: Color(0xFFFFDAD6), fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

/// Role banner + hero card at the top of the admin screen.
class NogmHero extends StatelessWidget {
  final String kicker;
  final String title;
  const NogmHero({super.key, required this.kicker, required this.title});

  @override
  Widget build(BuildContext context) => Container(
    height: 120,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    alignment: AlignmentDirectional.bottomStart,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0x66003844), Color(0xF2001A22)],
      ),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          kicker,
          style: const TextStyle(color: Color(0xFFD3A34E), fontSize: 11),
        ),
        const SizedBox(height: 4),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

/// Child row for the marking screens: initial avatar, name, status line and a
/// round check button. [onChanged] == null means disabled.
class NogmMarkRow extends StatelessWidget {
  final String name;
  final bool checked;
  final String? status;
  final String? warning;
  final ValueChanged<bool>? onChanged;
  final bool busy;

  const NogmMarkRow({
    super.key,
    required this.name,
    required this.checked,
    required this.onChanged,
    this.status,
    this.warning,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    final initial = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: checked
            ? const Color(0xFF009CA6).withValues(alpha: 0.18)
            : Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: checked
              ? const Color(0xFF7FE6EC).withValues(alpha: 0.4)
              : Colors.white.withValues(alpha: 0.08),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled ? () => onChanged!(!checked) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFFD3A34E).withValues(alpha: 0.2),
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Color(0xFFD3A34E),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        color: AppColors.textOnDark,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (warning != null)
                      Text(
                        warning!,
                        style: const TextStyle(
                          color: AppColors.warning,
                          fontSize: 12,
                        ),
                      )
                    else if (status != null)
                      Text(
                        status!,
                        style: TextStyle(
                          color: checked
                              ? const Color(0xFF7FE6EC)
                              : AppColors.textOnDarkMuted,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: checked
                        ? const Color(0xFF009CA6)
                        : Colors.white.withValues(alpha: 0.08),
                  ),
                  child: Icon(
                    !enabled
                        ? Icons.lock_outline_rounded
                        : (checked
                              ? Icons.check_rounded
                              : Icons.radio_button_unchecked),
                    size: 18,
                    color: Colors.white,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
