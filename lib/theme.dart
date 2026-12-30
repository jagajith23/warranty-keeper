import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

/// Black, white and one accent the person picks.
const accents = <(String, Color)>[
  ('Lime', Color(0xFFC6F24E)),
  ('Yellow', Color(0xFFFFE066)),
  ('Sky', Color(0xFF8FC6FF)),
  ('Lavender', Color(0xFFC7AEFF)),
  ('Coral', Color(0xFFFF9B8F)),
  ('Pink', Color(0xFFFFA6D3)),
];

const black = Color(0xFF000000);
const white = Color(0xFFFFFFFF);
const grey = Color(0xFFB2B2B2);
const panel = Color(0xFF1B1B1B);

/// White at a given strength, for lines and edges.
Color line(double a) => white.withValues(alpha: a);

/// Satoshi for everything read or tapped. It has no ₹, so Bricolage stands in for that.
TextStyle body(double size, {FontWeight weight = FontWeight.w400, Color color = white, double? height, double spacing = 0}) =>
    TextStyle(
      fontFamily: 'Satoshi',
      fontFamilyFallback: const ['Bricolage'],
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: spacing,
      fontFeatures: const [FontFeature.tabularFigures()],
      leadingDistribution: TextLeadingDistribution.even,
    );

/// Bricolage Grotesque for headings and big numbers. It is one variable file, so the
/// weight is set on its axis.
TextStyle display(double size, {double weight = 700, Color color = white, double height = 1.15, double spacing = -.03}) =>
    TextStyle(
      fontFamily: 'Bricolage',
      fontSize: size,
      fontVariations: [FontVariation('wght', weight), FontVariation('opsz', size.clamp(12, 96))],
      color: color,
      height: height,
      letterSpacing: size * spacing,
      leadingDistribution: TextLeadingDistribution.even,
    );

/// Corner sizes. Corners are squircles; the shapes stay rectangles.
const rTile = 15.0, rPill = 18.0, rChip = 14.0, rField = 10.0, rMini = 7.0, rSheet = 34.0;

ShapeBorder squircle(double r, {Color? side, double width = 1}) => RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(r),
      side: side == null ? BorderSide.none : BorderSide(color: side, width: width),
    );

ThemeData buildTheme(Color accent) => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: black,
      fontFamily: 'Satoshi',
      fontFamilyFallback: const ['Bricolage'],
      splashFactory: NoSplash.splashFactory,
      // short messages: a dark card off the bottom edge rather than a white strip
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: panel,
        elevation: 0,
        contentTextStyle: body(14, height: 1.4),
        actionTextColor: accent,
        shape: squircle(rChip, side: line(.3)),
      ),
      highlightColor: line(.06),
      colorScheme: ColorScheme.dark(primary: accent, onPrimary: black, surface: black, onSurface: white),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: .35),
        selectionHandleColor: accent,
      ),
    );

const systemBars = SystemUiOverlayStyle(
  statusBarColor: Color(0x00000000),
  statusBarIconBrightness: Brightness.light,
  systemNavigationBarColor: black,
  systemNavigationBarIconBrightness: Brightness.light,
);
