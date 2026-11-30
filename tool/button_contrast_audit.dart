// Button contrast audit.
//
// Usage: dart run tool/button_contrast_audit.dart [path ...]   (default: lib)
//
// Finds every `styleFrom(` / `ButtonStyle(` block, resolves literal
// `Color(0x..)`, `Colors.*`, `AppColors.*` and palette constants (teal700 ...),
// and prints file:line, bg, fg, ratio and flags:
//   NO-FG        backgroundColor set without foregroundColor
//   LOW          bg/fg ratio < 4.5
//   FG-ONLY-LOW  foreground-only style that fails 4.5:1 on BOTH the light
//                M3 dialog surface (surfaceContainerHigh #E4EAE5) and the
//                dark scaffold (#003844)
//   SIDE-LOW     border color fails 3:1 on both surfaces
//   UNRESOLVED   a color expression that could not be resolved
// A ternary/multi-color expression is checked for every combination; alpha
// (withOpacity/withValues) is composited over the counterpart color.
//   SURFACE-MISMATCH  readableOn(<dark surface>) inside a light Dialog/sheet,
//                or readableOn(Colors.white, ..) inside a Dialog without a
//                backgroundColor (M3 dialogs are surfaceContainerHigh, not
//                white: use dialogSurfaceOf(context) / cardSurfaceOf(context)).
// `--self-test` runs the heuristic's built-in checks and exits 1 on failure.
// Exit code is 1 when anything is flagged.
import 'dart:io';
import 'dart:math' as math;

class C {
  final int r, g, b;
  final double a;
  const C(this.r, this.g, this.b, [this.a = 1]);
  factory C.hex(int v) =>
      C((v >> 16) & 255, (v >> 8) & 255, v & 255, ((v >> 24) & 255) / 255);
  String get hex =>
      '#${((r << 16) | (g << 8) | b).toRadixString(16).padLeft(6, '0').toUpperCase()}'
      '${a < 1 ? '@${a.toStringAsFixed(2)}' : ''}';
  C over(C bg) => C((r * a + bg.r * (1 - a)).round(),
      (g * a + bg.g * (1 - a)).round(), (b * a + bg.b * (1 - a)).round());
}

double lum(C c) {
  double ch(int v) {
    final s = v / 255;
    return s <= 0.03928 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double ratio(C a, C b) {
  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

final white = C.hex(0xFFFFFFFF);
final scaffold = C.hex(0xFF003844);
/// Light surface a default M3 Dialog renders (colorScheme.surfaceContainerHigh
/// for the teal100 seed); what dialogSurfaceOf(context) returns.
final dialogLight = C.hex(0xFFE4EAE5);

C pal(int v) => C.hex(v);
final Map<String, C> named = {
  'teal900': pal(0xFF003844), 'teal800': pal(0xFF004D56), 'teal700': pal(0xFF005A69),
  'teal600': pal(0xFF00707B), 'teal500': pal(0xFF009CA6), 'teal400': pal(0xFF00B3B8),
  'teal300': pal(0xFF75D1CF), 'teal200': pal(0xFFB2E6E3), 'teal100': pal(0xFFD4FFEE),
  'teal50': pal(0xFFEFFDFD), 'brown900': pal(0xFF4C2F1F), 'brown700': pal(0xFF8B5A3C),
  'brown500': pal(0xFFB97C3A), 'brown300': pal(0xFFD3A34E), 'brown100': pal(0xFFF9E4C9),
  'red700': pal(0xFFE63946), 'red500': pal(0xFFFF4D6D), 'red300': pal(0xFFFF758F),
  'sage50': pal(0xFFF5F6F1), 'sage100': pal(0xFFE6E8D9), 'sage300': pal(0xFFC3C9B3),
  'sage500': pal(0xFFA4AC85), 'sage600': pal(0xFF8D946E), 'sage700': pal(0xFF737A57),
  'sage900': pal(0xFF4A4F3A), 'tawny': pal(0xFFBE8961),
  'AppColors.primary': pal(0xFF009CA6), 'AppColors.primaryDark': pal(0xFF005A69),
  'AppColors.primaryDeep': pal(0xFF003844), 'AppColors.primaryLight': pal(0xFFD4FFEE),
  'AppColors.accent': pal(0xFFD3A34E), 'AppColors.accentDark': pal(0xFFB97C3A),
  'AppColors.background': pal(0xFF003844), 'AppColors.surface': pal(0xFF004D56),
  'AppColors.surfaceMuted': pal(0xFF005A69), 'AppColors.surfacePanel': pal(0xFF75D1CF),
  'AppColors.surfaceLight': pal(0xFFEFFDFD), 'AppColors.textOnDark': pal(0xFFFFFFFF),
  'AppColors.textOnDarkMuted': pal(0xB3FFFFFF), 'AppColors.textOnDarkFaint': pal(0x80FFFFFF),
  'AppColors.textOnLight': pal(0xFF003844), 'AppColors.textOnLightMuted': pal(0xFF4A5B60),
  'AppColors.success': pal(0xFF8D946E), 'AppColors.warning': pal(0xFFB97C3A),
  'AppColors.danger': pal(0xFFE63946), 'AppColors.info': pal(0xFF00B3B8),
  'AppColors.iconOnDark': pal(0xFFFFFFFF), 'AppColors.iconOnLight': pal(0xFF003844),
  'Colors.white': pal(0xFFFFFFFF), 'Colors.black': pal(0xFF000000),
  'Colors.transparent': pal(0x00000000),
  'Colors.white70': pal(0xB3FFFFFF), 'Colors.white54': pal(0x8AFFFFFF),
  'Colors.white60': pal(0x99FFFFFF), 'Colors.white38': pal(0x62FFFFFF),
  'Colors.black87': pal(0xDD000000), 'Colors.black54': pal(0x8A000000),
  'Colors.black45': pal(0x73000000), 'Colors.black38': pal(0x62000000),
  'Colors.grey': pal(0xFF9E9E9E), 'Colors.red': pal(0xFFF44336),
  'Colors.green': pal(0xFF4CAF50), 'Colors.blue': pal(0xFF2196F3),
  'Colors.orange': pal(0xFFFF9800), 'Colors.amber': pal(0xFFFFC107),
  'Colors.purple': pal(0xFF9C27B0), 'Colors.teal': pal(0xFF009688),
  'Colors.indigo': pal(0xFF3F51B5), 'Colors.pink': pal(0xFFE91E63),
  'Colors.yellow': pal(0xFFFFEB3B),
};
// Material swatches: name -> {shade: hex}
const swatches = <String, Map<int, int>>{
  'red': {50: 0xFFEBEE, 100: 0xFFCDD2, 200: 0xEF9A9A, 300: 0xE57373, 400: 0xEF5350, 500: 0xF44336, 600: 0xE53935, 700: 0xD32F2F, 800: 0xC62828, 900: 0xB71C1C},
  'green': {50: 0xE8F5E9, 100: 0xC8E6C9, 200: 0xA5D6A7, 300: 0x81C784, 400: 0x66BB6A, 500: 0x4CAF50, 600: 0x43A047, 700: 0x388E3C, 800: 0x2E7D32, 900: 0x1B5E20},
  'blue': {50: 0xE3F2FD, 100: 0xBBDEFB, 200: 0x90CAF9, 300: 0x64B5F6, 400: 0x42A5F5, 500: 0x2196F3, 600: 0x1E88E5, 700: 0x1976D2, 800: 0x1565C0, 900: 0x0D47A1},
  'grey': {50: 0xFAFAFA, 100: 0xF5F5F5, 200: 0xEEEEEE, 300: 0xE0E0E0, 400: 0xBDBDBD, 500: 0x9E9E9E, 600: 0x757575, 700: 0x616161, 800: 0x424242, 900: 0x212121},
  'orange': {50: 0xFFF3E0, 100: 0xFFE0B2, 200: 0xFFCC80, 300: 0xFFB74D, 400: 0xFFA726, 500: 0xFF9800, 600: 0xFB8C00, 700: 0xF57C00, 800: 0xEF6C00, 900: 0xE65100},
  'amber': {50: 0xFFF8E1, 100: 0xFFECB3, 200: 0xFFE082, 300: 0xFFD54F, 400: 0xFFCA28, 500: 0xFFC107, 600: 0xFFB300, 700: 0xFFA000, 800: 0xFF8F00, 900: 0xFF6F00},
  'purple': {50: 0xF3E5F5, 100: 0xE1BEE7, 200: 0xCE93D8, 300: 0xBA68C8, 400: 0xAB47BC, 500: 0x9C27B0, 600: 0x8E24AA, 700: 0x7B1FA2, 800: 0x6A1B9A, 900: 0x4A148C},
  'teal': {50: 0xE0F2F1, 100: 0xB2DFDB, 200: 0x80CBC4, 300: 0x4DB6AC, 400: 0x26A69A, 500: 0x009688, 600: 0x00897B, 700: 0x00796B, 800: 0x00695C, 900: 0x004D40},
  'indigo': {50: 0xE8EAF6, 100: 0xC5CAE9, 200: 0x9FA8DA, 300: 0x7986CB, 400: 0x5C6BC0, 500: 0x3F51B5, 600: 0x3949AB, 700: 0x303F9F, 800: 0x283593, 900: 0x1A237E},
  'pink': {50: 0xFCE4EC, 100: 0xF8BBD0, 200: 0xF48FB1, 300: 0xF06292, 400: 0xEC407A, 500: 0xE91E63, 600: 0xD81B60, 700: 0xC2185B, 800: 0xAD1457, 900: 0x880E4F},
};

C readableFilled(C bg) {
  final on = ratio(white, bg) >= ratio(scaffold, bg) ? white : scaffold;
  if (ratio(on, bg) >= 4.5) return bg;
  for (var i = 1; i <= 40; i++) {
    final t = i / 40;
    // Mirrors Color.lerp toward black (channel-wise, rounded).
    final c = C((bg.r * (1 - t)).round(), (bg.g * (1 - t)).round(), (bg.b * (1 - t)).round());
    if (ratio(white, c) >= 4.5) return c;
  }
  return C.hex(0xFF000000);
}

/// Returns resolved colors for an expression, or null when unresolvable.
List<C>? resolve(String expr, Map<String, String> consts) {
  expr = expr.trim();
  if (expr.isEmpty) return null;
  // Strip alpha modifiers but remember them.
  double? alpha;
  final am = RegExp(r'\.(?:withOpacity|withValues)\(\s*(?:alpha:\s*)?([0-9.]+)\s*\)').firstMatch(expr);
  if (am != null) {
    alpha = double.tryParse(am.group(1)!);
    expr = expr.replaceFirst(am.group(0)!, '');
  }
  expr = expr.replaceAll(RegExp(r'\bconst\s+'), '').trim();
  List<C>? base;
  // Ternary: resolve both branches.
  final t = RegExp(r'^[^?]+\?(.+):(.+)$', dotAll: true).firstMatch(expr);
  if (t != null) {
    final a = resolve(t.group(1)!, consts), b = resolve(t.group(2)!, consts);
    if (a == null || b == null) return null;
    base = [...a, ...b];
  } else {
    expr = expr.replaceAll(RegExp(r'\s+'), '').replaceAll(',)', ')');
    expr = expr.replaceAll(RegExp(r'^\((.*)\)$'), r'$1');
    expr = expr.replaceAll(RegExp(r'\]!'), ']');
    final rfM = RegExp(r'^readableFilled\((.*)\)$').firstMatch(expr);
    if (rfM != null) {
      final inner = resolve(rfM.group(1)!, consts);
      if (inner == null) return null;
      return [for (final b in inner) readableFilled(b)];
    }
    final onM = RegExp(r'^onColorFor\((.*)\)$').firstMatch(expr);
    if (onM != null) {
      final inner = resolve(onM.group(1)!, consts);
      if (inner == null) return null;
      return [
        for (final b in inner)
          ratio(white, b) >= ratio(scaffold, b) ? white : scaffold
      ];
    }
    final hexM = RegExp(r'^Color\(0x([0-9A-Fa-f]{8})\)$').firstMatch(expr);
    final shade = RegExp(r'^Colors\.([a-z]+)(?:\.shade(\d+)|\[(\d+)\])$').firstMatch(expr);
    if (hexM != null) {
      base = [C.hex(int.parse(hexM.group(1)!, radix: 16))];
    } else if (shade != null && swatches[shade.group(1)] != null) {
      final v = swatches[shade.group(1)]![int.parse(shade.group(2) ?? shade.group(3)!)];
      if (v == null) return null;
      base = [C.hex(0xFF000000 | v)];
    } else if (named.containsKey(expr)) {
      base = [named[expr]!];
    } else if (consts.containsKey(expr)) {
      return resolve(consts[expr]!, consts);
    }
  }
  if (base == null) return null;
  if (alpha != null) base = [for (final c in base) C(c.r, c.g, c.b, alpha)];
  return base;
}

/// Extracts the balanced-paren argument text starting at the '(' at [open].
String balanced(String s, int open) {
  var d = 0;
  for (var i = open; i < s.length; i++) {
    if (s[i] == '(') d++;
    if (s[i] == ')' && --d == 0) return s.substring(open + 1, i);
  }
  return s.substring(open + 1);
}

/// Top-level `name: value` pairs of an argument list.
Map<String, String> topArgs(String args) {
  final out = <String, String>{};
  var depth = 0, start = 0;
  final parts = <String>[];
  for (var i = 0; i < args.length; i++) {
    final ch = args[i];
    if ('([{'.contains(ch)) depth++;
    if (')]}'.contains(ch)) depth--;
    if (ch == ',' && depth == 0) {
      parts.add(args.substring(start, i));
      start = i + 1;
    }
  }
  parts.add(args.substring(start));
  for (final p in parts) {
    final m = RegExp(r'^\s*([A-Za-z]+)\s*:\s*(.*)$', dotAll: true).firstMatch(p);
    if (m != null) out[m.group(1)!] = m.group(2)!.trim();
  }
  return out;
}

String fmt(List<C>? l) => l == null ? '?' : l.map((c) => c.hex).join('|');

int flagged = 0, total = 0;

void audit(File f) {
  final src = f.readAsStringSync();
  final consts = <String, String>{};
  for (final m in RegExp(r'(?:final|const)\s+(?:Color\s+)?(\w+)\s*=\s*([^;]+);').allMatches(src)) {
    consts[m.group(1)!] = m.group(2)!;
  }
  for (final m in RegExp(r'(?:\bstyleFrom|\bButtonStyle)\(').allMatches(src)) {
    final open = m.end - 1;
    final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
    final args = topArgs(balanced(src, open));
    total++;
    final flags = <String>[];
    String? bgS = args['backgroundColor'], fgS = args['foregroundColor'];
    // ButtonStyle uses WidgetStateProperty wrappers; pull colors from inside.
    String inner(String? s) => s ?? '';
    final isBs = m.group(0)!.startsWith('ButtonStyle');
    List<C>? bg, fg;
    bool bgSet = bgS != null, fgSet = fgS != null;
    if (isBs) {
      List<C> collect(String s) {
        final r = <C>[];
        for (final cm in RegExp(r'(?:Colors\.[A-Za-z]+(?:\.shade\d+|\[\d+\])?|AppColors\.\w+|Color\(\s*0x[0-9A-Fa-f]{8}\s*\)|\bteal\d+|\bred\d+|\bbrown\d+|\bsage\d+)(?:\.with(?:Opacity|Values)\([^)]*\))?').allMatches(s)) {
          final v = resolve(cm.group(0)!, consts);
          if (v != null) r.addAll(v);
        }
        return r;
      }
      bg = bgSet ? collect(inner(bgS)) : null;
      fg = fgSet ? collect(inner(fgS)) : null;
      if (bgSet && bg!.isEmpty) flags.add('UNRESOLVED(bg)');
      if (fgSet && fg!.isEmpty) flags.add('UNRESOLVED(fg)');
    } else {
      if (bgSet) {
        bg = resolve(bgS, consts);
        if (bg == null) flags.add('UNRESOLVED(bg: ${bgS.replaceAll(RegExp(r"\s+"), " ")})');
      }
      if (fgSet) {
        fg = resolve(fgS, consts);
        if (fg == null) flags.add('UNRESOLVED(fg: ${fgS.replaceAll(RegExp(r"\s+"), " ")})');
      }
    }
    // Runtime-computed colors guaranteed readable by construction:
    //   bg: X | readableFilled(X), fg: onColorFor(bg-expr) | readableOn(X, ..)
    String norm(String? v) => (v ?? '').replaceAll(RegExp(r'\s+'), '').replaceAll('!', '');
    final nb = norm(bgS), nf = norm(fgS);
    if (bgSet && fgSet && (bg == null || fg == null)) {
      final inner = RegExp(r'^readableFilled\((.*)\)$').firstMatch(nb)?.group(1);
      final ok = nf == 'onColorFor($nb)' ||
          (inner != null && nf == 'onColorFor($nb)') ||
          nf.startsWith('readableOn($nb,');
      if (ok) {
        flags.removeWhere((x) => x.startsWith('UNRESOLVED'));
        stdout.writeln('note ${f.path}:$line ok-by-construction: ${nf.length > 60 ? nf.substring(0, 60) : nf}');
      }
    }
    if (fgSet && fg == null && nf.startsWith('readableOn(')) {
      flags.removeWhere((x) => x.startsWith('UNRESOLVED'));
      stdout.writeln('note ${f.path}:$line ok-by-construction: readableOn');
    }
    final opaqueBg = bg?.where((c) => c.a > 0.01).toList() ?? [];
    final hasIconColor = args.containsKey('iconColor');
    var worst = double.infinity;
    if (bgSet && fgSet && bg != null && fg != null) {
      for (final b in bg) {
        for (final g in fg) {
          if (b.a < 0.01) continue; // transparent bg: sits on the surface
          final bb = b.over(scaffold); // translucent bg: assume dark scaffold
          worst = math.min(worst, ratio(g.over(bb), bb));
        }
      }
      if (worst < 4.5) flags.add('LOW');
    } else if (bgSet && !fgSet && opaqueBg.isNotEmpty) {
      flags.add('NO-FG');
    } else if (!bgSet && fgSet && fg != null) {
      for (final g in fg) {
        final onW = ratio(g.over(dialogLight), dialogLight), onD = ratio(g.over(scaffold), scaffold);
        worst = math.min(worst, math.max(onW, onD));
      }
      if (worst < 4.5) flags.add('FG-ONLY-LOW');
    }
    if (bgSet && hasIconColor == false && opaqueBg.isNotEmpty && args['foregroundColor'] != null) {
      // icons inherit foregroundColor in styleFrom; nothing to flag.
    }
    final side = args['side'];
    if (side != null) {
      final sm = RegExp(r'color:\s*([^,)]+(?:\([^)]*\))?)').firstMatch(side);
      final sc = sm == null ? null : resolve(sm.group(1)!, consts);
      if (sc != null) {
        for (final c in sc) {
          final onW = ratio(c.over(dialogLight), dialogLight), onD = ratio(c.over(scaffold), scaffold);
          if (math.max(onW, onD) < 3.0) {
            flags.add('SIDE-LOW(${c.hex})');
            break;
          }
        }
      }
    }
    if (flags.isNotEmpty) flagged++;
    final status = flags.isEmpty ? 'ok  ' : 'FLAG';
    final r = worst.isFinite ? worst.toStringAsFixed(2) : '-';
    if (flags.isNotEmpty || Platform.environment['AUDIT_ALL'] == '1') {
      stdout.writeln('$status ${f.path}:$line bg=${fmt(bg)} fg=${fmt(fg)} ratio=$r ${flags.join(' ')}');
    }
  }
}

/// Heuristic: `readableOn(<dark surface>, ...)` inside a Dialog/AlertDialog/
/// bottom sheet (light by default) means the color was nudged for the wrong
/// surface; so does `readableOn(Colors.white, ...)` inside a Dialog, whose M3
/// surface is surfaceContainerHigh (#E4EAE5), not white. Dialogs/sheets that
/// set their own `backgroundColor:` are skipped, and the theme-aware
/// `dialogSurfaceOf(` / `cardSurfaceOf(` surfaces are always accepted.
/// Returns 'file:line message' strings; also used by the self-test below.
List<String> surfaceMismatches(String path, String src) {
  final out = <String>[];
  final spans = <List<int>>[]; // [start, end, isDialog]
  for (final m in RegExp(r'(?:\b(?:Alert|Simple)?Dialog|\bshowModalBottomSheet|\bBottomSheet)\(').allMatches(src)) {
    final open = m.end - 1;
    final args = balanced(src, open);
    if (topArgs(args).containsKey('backgroundColor')) continue;
    spans.add([open, open + args.length + 2, m.group(0)!.contains('Dialog') ? 1 : 0]);
  }
  final consts = <String, String>{};
  for (final m in RegExp(r'readableOn\(').allMatches(src)) {
    final open = m.end - 1;
    final args = balanced(src, open);
    var depth = 0, end = args.length;
    for (var i = 0; i < args.length; i++) {
      final ch = args[i];
      if ('([{'.contains(ch)) depth++;
      if (')]}'.contains(ch)) depth--;
      if (ch == ',' && depth == 0) { end = i; break; }
    }
    final surfaceExpr = args.substring(0, end).trim();
    if (RegExp(r'^(?:dialogSurfaceOf|cardSurfaceOf)\(').hasMatch(surfaceExpr)) continue;
    final surface = resolve(surfaceExpr, consts);
    if (surface == null || surface.length != 1 || surface.first.a < 0.99) continue;
    final c = surface.first;
    final isWhite = c.r == 255 && c.g == 255 && c.b == 255;
    final inside = spans.where((sp) => open > sp[0] && open < sp[1]).toList();
    if (inside.isEmpty) continue;
    final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
    if (lum(c) < 0.2) {
      out.add('$path:$line SURFACE-MISMATCH readableOn($surfaceExpr, ...) inside a light Dialog/sheet');
    } else if (isWhite && inside.any((sp) => sp[2] == 1)) {
      out.add('$path:$line SURFACE-MISMATCH readableOn($surfaceExpr, ...) inside a Dialog (surface is surfaceContainerHigh; use dialogSurfaceOf(context))');
    }
  }
  return out;
}

/// Returns the number of failed checks (each failure is printed).
int selfTest() {
  const dlg = 'Widget b() => Dialog(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: readableOn(%s, Colors.green))));';
  final cases = <String, int>{
    // Dark surface nudged inside a light dialog.
    dlg.replaceFirst('%s', 'AppColors.background'): 1,
    // White is not the M3 dialog surface.
    dlg.replaceFirst('%s', 'Colors.white'): 1,
    'Widget b() => AlertDialog(actions: [TextButton(style: TextButton.styleFrom(foregroundColor: readableOn(Colors.white, Colors.red)))]);': 1,
    // Theme-aware surfaces are accepted.
    dlg.replaceFirst('%s', 'dialogSurfaceOf(context)'): 0,
    dlg.replaceFirst('%s', 'cardSurfaceOf(context)'): 0,
    // Outside any dialog: not this heuristic's business.
    'Widget b() => OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: readableOn(AppColors.background, Colors.green)));': 0,
    'Widget b() => Container(color: Colors.white, child: TextButton(style: TextButton.styleFrom(foregroundColor: readableOn(Colors.white, Colors.red))));': 0,
    // Dialog with its own background: skipped.
    'Widget b() => AlertDialog(backgroundColor: teal900, actions: [TextButton(style: TextButton.styleFrom(foregroundColor: readableOn(AppColors.background, Colors.green)))]);': 0,
    'Widget b() => Dialog(backgroundColor: Colors.white, child: TextButton(style: TextButton.styleFrom(foregroundColor: readableOn(Colors.white, Colors.red))));': 0,
  };
  var failures = 0;
  cases.forEach((src, want) {
    final got = surfaceMismatches('t', src).length;
    if (got != want) {
      failures++;
      stdout.writeln('self-test FAIL: expected $want mismatch(es), got $got for: $src');
    }
  });
  return failures;
}

void main(List<String> argv) {
  if (argv.contains('--self-test')) {
    final failures = selfTest();
    if (failures > 0) {
      stdout.writeln('self-test failed: $failures case(s)');
      exit(1);
    }
    stdout.writeln('self-test ok');
    return;
  }
  final roots = argv.isEmpty ? ['lib'] : argv;
  final files = <File>[];
  for (final r in roots) {
    if (FileSystemEntity.isFileSync(r)) {
      files.add(File(r));
    } else {
      for (final e in Directory(r).listSync(recursive: true)) {
        if (e is File && e.path.endsWith('.dart')) files.add(e);
      }
    }
  }
  files.sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    audit(f);
    for (final m in surfaceMismatches(f.path, f.readAsStringSync())) {
      flagged++;
      stdout.writeln('FLAG $m');
    }
  }
  stdout.writeln('--- $total style blocks, $flagged flagged');
  exit(flagged == 0 ? 0 : 1);
}
