import 'package:flutter/material.dart';

/// Stitch «Sacred Teal & Radiant Gold» building blocks shared by the main
/// child screens (home, Bible, hymns, lessons, store …).
class Stitch {
  static const gold = Color(0xFFD3A34E);
  static const goldDeep = Color(0xFFB97C3A);
  static const teal = Color(0xFF009CA6);
  static const aqua = Color(0xFF7FE6EC);
  static const mint = Color(0xFF6FCF97);
  static const ink = Color(0xFFE6FAF6);
  static const inkMuted = Color(0xB3E6FAF6);
  static const card = Color(0xB3004D56);
  static const ground = Color(0xFF003844);
}

/// Translucent teal card (16 radius) — the base surface on every screen.
class StitchCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool highlighted;
  final VoidCallback? onTap;
  const StitchCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.highlighted = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    decoration: BoxDecoration(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(
        color: highlighted
            ? Stitch.gold.withValues(alpha: 0.6)
            : Colors.white.withValues(alpha: 0.08),
        width: highlighted ? 1.5 : 1,
      ),
      boxShadow: highlighted
          ? [
              BoxShadow(
                color: Stitch.gold.withValues(alpha: 0.18),
                blurRadius: 24,
              ),
            ]
          : null,
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

/// Small rounded label: "درس هذا الأسبوع", "طقس سنوي", "+10 نقطة".
class StitchPill extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final bool dot;
  const StitchPill(
    this.label, {
    super.key,
    this.color = Stitch.aqua,
    this.icon,
    this.dot = false,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dot)
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        if (icon != null) ...[
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
        ],
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

/// Rounded progress bar with an optional label row above it.
class StitchProgress extends StatelessWidget {
  final double value;
  final String? label;
  final String? trailing;
  final Color color;
  const StitchProgress({
    super.key,
    required this.value,
    this.label,
    this.trailing,
    this.color = Stitch.mint,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (label != null || trailing != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              if (label != null)
                Expanded(
                  child: Text(
                    label!,
                    style: const TextStyle(
                      color: Stitch.inkMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
        ),
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: LinearProgressIndicator(
          minHeight: 7,
          value: value.clamp(0, 1).toDouble(),
          color: color,
          backgroundColor: Colors.white.withValues(alpha: 0.1),
        ),
      ),
    ],
  );
}

/// Full-width primary button (teal by default, gold for milestones).
class StitchButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool gold;
  const StitchButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.gold = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = gold
        ? const [Color(0xFFF1BE66), Stitch.goldDeep]
        : const [Stitch.teal, Color(0xFF00727A)];
    final fg = gold ? Stitch.ground : Colors.white;
    return Opacity(
      opacity: onPressed == null ? 0.5 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(colors: colors),
          boxShadow: [
            BoxShadow(
              color: colors.first.withValues(alpha: 0.3),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onPressed,
            child: SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(icon, color: fg, size: 20),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Round-cornered icon tile with a caption (the «المحطات السريعة» grid).
class StitchStation extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final bool muted;
  const StitchStation({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Stitch.teal,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: BorderRadius.circular(16),
    onTap: onTap,
    child: Opacity(
      opacity: muted ? 0.55 : 1,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color, Color.lerp(color, Colors.black, 0.35)!],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Stitch.ink, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

/// Section heading row: bold title + optional action text.
class StitchHeading extends StatelessWidget {
  final String title;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;
  const StitchHeading(
    this.title, {
    super.key,
    this.icon,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: Stitch.gold, size: 22),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (action != null)
          TextButton(
            onPressed: onAction,
            child: Text(
              action!,
              style: const TextStyle(color: Stitch.aqua, fontSize: 13),
            ),
          ),
      ],
    ),
  );
}

/// Two-line stat chip («٥ أيام التزام» / «٣٤٠ نقطة»).
class StitchStatChip extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final VoidCallback? onTap;
  const StitchStatChip({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
    this.color = Stitch.gold,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Stitch.card,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    label,
                    style: const TextStyle(
                      color: Stitch.inkMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Stitch page frame: deep-teal gradient with the app's faint pattern.
class StitchScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final Widget? bottomNavigationBar;
  const StitchScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFF003844), Color(0xFF00727A), Color(0xFF009CA6)],
      ),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: Opacity(
            opacity: 0.35,
            child: Image.asset(
              'assets/images/bg.png',
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
            ),
          ),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
          floatingActionButton: floatingActionButton,
          floatingActionButtonLocation: floatingActionButtonLocation,
          bottomNavigationBar: bottomNavigationBar,
        ),
      ],
    ),
  );
}

/// Menu row on a Stitch card: coloured icon tile, title + subtitle, chevron.
/// Used for the staff hubs (attendance, admin …) so they match the home tab.
class StitchMenuTile extends StatelessWidget {
  final IconData icon;

  /// Gradient of the icon tile (keeps each item's colour cue).
  final List<Color> colors;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// Red count on the chevron; hidden when 0.
  final int badge;

  const StitchMenuTile({
    super.key,
    required this.icon,
    required this.colors,
    required this.title,
    this.subtitle,
    this.onTap,
    this.badge = 0,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: Stitch.card,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: Colors.white, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          color: Stitch.inkMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: badge > 0,
                label: Text(badge > 99 ? '99+' : '$badge'),
                backgroundColor: const Color(0xFFE63946),
                child: const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: Stitch.aqua,
                  size: 16,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Small gold section title above a group of [StitchMenuTile]s.
class StitchSectionLabel extends StatelessWidget {
  final String text;
  const StitchSectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, bottom: 12, right: 4, left: 4),
    child: Text(
      text,
      style: const TextStyle(
        color: Stitch.gold,
        fontSize: 15,
        fontWeight: FontWeight.bold,
      ),
    ),
  );
}

/// Greeting / page banner: a gold-edged Stitch card with title, subtitle
/// and a gold icon tile.
class StitchBanner extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  const StitchBanner({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => StitchCard(
    highlighted: true,
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: const TextStyle(color: Stitch.inkMuted, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
        Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: Stitch.gold.withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(icon, color: Stitch.gold, size: 26),
        ),
      ],
    ),
  );
}

/// Page header for pushed screens: round back button, white title with an
/// optional muted subtitle, a gold icon tile and optional actions. Transparent
/// so the Stitch background shows through (use inside [StitchScaffold]).
class StitchPageHeader extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final List<Widget> actions;
  final bool showBack;

  const StitchPageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.actions = const [],
    this.showBack = true,
  });

  @override
  Size get preferredSize => const Size.fromHeight(76);

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        children: [
          if (showBack && Navigator.of(context).canPop()) ...[
            Material(
              color: Stitch.card,
              shape: const CircleBorder(),
              child: InkWell(
                key: const Key('stitch-back'),
                customBorder: const CircleBorder(),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(
                  width: 42,
                  height: 42,
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          if (icon != null) ...[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Stitch.gold.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: Stitch.gold, size: 22),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Stitch.inkMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    ),
  );
}
