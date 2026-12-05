import 'package:flutter/material.dart';

/// 4Leaf Software & Development look: dark circuit-board green, neon
/// lime glow, purple ring accents, gold highlights.
abstract final class LD {
  static const bg = Color(0xFF050B07);
  static const bg2 = Color(0xFF07120A);
  static const surface = Color(0xFF0C1910);
  static const surface2 = Color(0xFF122318);
  static const neon = Color(0xFF39FF14);
  static const lime = Color(0xFFB6FF3B);
  static const leaf = Color(0xFF1FAA3C);
  static const purple = Color(0xFFB04CFF);
  static const gold = Color(0xFFFFD84D);
  static const pink = Color(0xFFFF4FA3);
  static const cyan = Color(0xFF25F4EE);
  static const red = Color(0xFFFF4D5E);
  static const text = Color(0xFFEAFFE9);
  static const muted = Color(0xFF8FB596);

  static const neonGradient = LinearGradient(colors: [neon, lime], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const purpleGradient =
      LinearGradient(colors: [Color(0xFF7B2CFF), purple], begin: Alignment.topLeft, end: Alignment.bottomRight);
  static const heroGradient = LinearGradient(
    colors: [Color(0xFF0F3A1A), Color(0xFF0A1F10), Color(0xFF1C0F2E)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<BoxShadow> glow(Color c, [double strength = 1]) => [
        BoxShadow(color: c.withValues(alpha: 0.45 * strength), blurRadius: 18 * strength, spreadRadius: 0.5),
      ];
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: LD.neon,
    brightness: Brightness.dark,
    primary: LD.neon,
    secondary: LD.purple,
    tertiary: LD.gold,
    surface: LD.surface,
    error: LD.red,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: LD.bg,
    canvasColor: LD.bg,
    textTheme: Typography.whiteMountainView.apply(bodyColor: LD.text, displayColor: LD.text),
    cardTheme: CardThemeData(
      color: LD.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: LD.neon.withValues(alpha: 0.18)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: LD.bg2,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: LD.neon.withValues(alpha: 0.25)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: LD.neon, width: 2),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: LD.surface2,
      selectedColor: LD.neon.withValues(alpha: 0.22),
      side: BorderSide(color: LD.neon.withValues(alpha: 0.25)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: LD.bg2,
      indicatorColor: LD.neon.withValues(alpha: 0.18),
      labelTextStyle: WidgetStateProperty.all(const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: LD.bg2,
      indicatorColor: LD.neon.withValues(alpha: 0.18),
      selectedLabelTextStyle: const TextStyle(color: LD.neon, fontWeight: FontWeight.w700),
      unselectedLabelTextStyle: const TextStyle(color: LD.muted),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? LD.bg : LD.muted),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? LD.neon : LD.surface2),
    ),
    sliderTheme: const SliderThemeData(activeTrackColor: LD.neon, thumbColor: LD.lime),
    dividerTheme: DividerThemeData(color: LD.neon.withValues(alpha: 0.12)),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: LD.surface2,
      contentTextStyle: TextStyle(color: LD.text, fontWeight: FontWeight.w600),
      behavior: SnackBarBehavior.floating,
    ),
  );
}

/// Card with a neon edge and soft glow.
class NeonCard extends StatelessWidget {
  const NeonCard({
    super.key,
    required this.child,
    this.color = LD.neon,
    this.padding = const EdgeInsets.all(16),
    this.gradient,
    this.glow = 0.5,
    this.onTap,
  });
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  final Gradient? gradient;
  final double glow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? LD.surface : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.4),
        boxShadow: glow > 0 ? LD.glow(color, glow) : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: box),
    );
  }
}

class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, this.style, this.gradient = LD.neonGradient});
  final String text;
  final TextStyle? style;
  final Gradient gradient;
  @override
  Widget build(BuildContext context) => ShaderMask(
        shaderCallback: (r) => gradient.createShader(r),
        blendMode: BlendMode.srcIn,
        child: Text(text, style: style),
      );
}

/// Big glowing pill button.
class NeonButton extends StatelessWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.gradient = LD.neonGradient,
    this.foreground = Colors.black,
    this.expand = false,
    this.big = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Gradient gradient;
  final Color foreground;
  final bool expand;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final child = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[Icon(icon, color: foreground, size: big ? 26 : 20), const SizedBox(width: 8)],
        Flexible(
          child: Text(label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: foreground, fontWeight: FontWeight.w900, fontSize: big ? 18 : 15, letterSpacing: .4)),
        ),
      ],
    );
    return Opacity(
      opacity: disabled ? 0.45 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: BorderRadius.circular(40),
          boxShadow: disabled ? null : LD.glow(gradient.colors.first, 0.9),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(40),
            onTap: onPressed,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: big ? 28 : 18, vertical: big ? 16 : 11),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.emoji, required this.label, required this.value, required this.color});
  final String emoji;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.22), LD.surface],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color.withValues(alpha: 0.18), boxShadow: LD.glow(color, .5)),
          child: Text(emoji, style: const TextStyle(fontSize: 20)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color)),
            ),
            Text(label, style: const TextStyle(fontSize: 12, color: LD.muted, fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.emoji, this.trailing});
  final String title;
  final String? emoji;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Row(children: [
          if (emoji != null) ...[Text(emoji!, style: const TextStyle(fontSize: 18)), const SizedBox(width: 8)],
          Expanded(
            child: Text(title.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.4, fontSize: 13, color: LD.lime)),
          ),
          ?trailing,
        ]),
      );
}

class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = LD.neon});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w800)),
      );
}

/// The 4Leaf emblem with a neon glow.
class LeafLogo extends StatelessWidget {
  const LeafLogo({super.key, this.size = 48});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: LD.glow(LD.neon, size > 60 ? 1.2 : .7)),
        child: ClipOval(child: Image.asset('assets/images/fourleaf_icon.png', fit: BoxFit.cover)),
      );
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.url, this.size = 36, this.fallback = '🍀', this.ring = LD.neon});
  final String? url;
  final double size;
  final String fallback;
  final Color ring;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: ring, width: 2), color: LD.surface2),
        child: ClipOval(
          child: url == null
              ? Center(child: Text(fallback, style: TextStyle(fontSize: size * .45)))
              : Image.network(url!,
                  fit: BoxFit.cover,
                  // decode small: avatars are tiny, the CDN files are not
                  cacheWidth: (size * 3).round(),
                  filterQuality: FilterQuality.medium,
                  errorBuilder: (_, _, _) => Center(child: Text(fallback, style: TextStyle(fontSize: size * .45)))),
        ),
      );
}

/// Screen scaffold used by every page: dark circuit gradient + title bar.
class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.title, this.emoji, required this.children, this.actions = const [], this.fab});
  final String title;
  final String? emoji;
  final List<Widget> children;
  final List<Widget> actions;
  final Widget? fab;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      floatingActionButton: fab,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(colors: [LD.bg2, LD.bg], begin: Alignment.topCenter, end: Alignment.bottomCenter),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: [
                  Row(children: [
                    if (canPop) IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back)),
                    if (emoji != null) ...[Text(emoji!, style: const TextStyle(fontSize: 26)), const SizedBox(width: 10)],
                    Expanded(
                      child: GradientText(title, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                    ),
                    ...actions,
                  ]),
                  const SizedBox(height: 8),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
