import 'package:material_ui/material_ui.dart';

/// Every color in the app. Screens must not use raw hex values.
abstract final class VoxColors {
  // Premium dark
  static const night = Color(0xFF050A30);
  static const nightDeep = Color(0xFF03061F);
  static const nightBar = Color(0xFF0A1147);
  static const tile = Color(0xFF101A55);
  static const tileLine = Color(0xFF2C3B92);
  static const tileLineOn = Color(0xFF8FB4FF);
  static const control = Color(0xFF16226B);
  static const walletPill = Color(0xFF1A3FC4);
  static const onDark = Color(0xFFFFFFFF);
  static const onDarkSoft = Color(0xFFC9D3FF);
  static const navIdleDark = Color(0xFFAEBBF2);

  // Soft light
  static const paper = Color(0xFFF2F4FF);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF0B1040);
  static const inkSoft = Color(0xFF4A5280);
  static const line = Color(0xFFDFE4F7);
  static const outline = Color(0xFFC3CBEC);
  static const selectedFill = Color(0xFFE1E9FF);
  static const switchOff = Color(0xFF737CA8);

  // Brand
  static const blue = Color(0xFF1D5CFF);
  static const blueText = Color(0xFF1746CC);
  static const violet = Color(0xFF5B3DF5);
  static const cyan = Color(0xFF35DDF5);
  static const magenta = Color(0xFFB02BE8);

  // Meaning
  static const danger = Color(0xFFDE1F3D);
  static const dangerText = Color(0xFFB0122E);
  static const accept = Color(0xFF0E8A43);
  static const online = Color(0xFF3DF08B);
  static const onlineText = Color(0xFF0B6B35);
  static const heart = Color(0xFFD6246E);
}

abstract final class VoxGradients {
  static const primary = LinearGradient(
    colors: [VoxColors.blue, VoxColors.violet],
  );
  static const card = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [VoxColors.blueText, VoxColors.violet],
  );
  static const tileOn = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [VoxColors.blue, Color(0xFF7A35F0)],
  );
  static const ring = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF19C8FF), VoxColors.blue, VoxColors.magenta],
  );
}

/// Text style in the app font. [line] is the line height in logical pixels.
TextStyle voxText(
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  double? line,
}) {
  return TextStyle(
    fontFamily: 'AnekBangla',
    fontFamilyFallback: const ['AnekDevanagari'],
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: (line ?? size * 1.4) / size,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

ThemeData buildVoxTheme() {
  return ThemeData(
    fontFamily: 'AnekBangla',
    fontFamilyFallback: const ['AnekDevanagari'],
    scaffoldBackgroundColor: VoxColors.paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: VoxColors.blue,
      primary: VoxColors.blue,
      surface: VoxColors.paper,
      onSurface: VoxColors.ink,
    ),
  );
}
