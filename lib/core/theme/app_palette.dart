import 'package:flutter/material.dart';

@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  // Canvas & Surfaces
  final Color pageVoid;
  final Color canvas;
  final Color canvasRaised;
  final Color surfaceSolid;
  // Brand / Signal
  final Color azure;
  final Color azureBright;
  final Color azureDeep;
  final Color cyan;
  final Color cyanBright;
  final Color violet;
  final Color violetLight;
  // Glass / Translucent
  final Color glassBg;
  final Color glassBgStrong;
  final Color glassBgHover;
  final Color glassStroke;
  final Color glassStrokeStrong;
  final Color divider;
  final Color glassTintAzure;
  final Color glassTintCyan;
  // Text
  final Color textStrong;
  final Color textBody;
  final Color textMuted;
  final Color textFaint;
  final Color textOnAccent;
  // Semantic
  final Color success;
  final Color successSoft;
  final Color warning;
  final Color warningSoft;
  final Color error;
  final Color errorSoft;
  final Color infoSoft;
  final Color violetSoft;
  // Aurora
  final Color auroraBase;
  final Color auroraAzure;
  final Color auroraCyan;
  final Color auroraViolet;
  // Depth & Nav
  final Color cardShadow;
  final Color navGlass;

  const AppPalette({
    required this.pageVoid,
    required this.canvas,
    required this.canvasRaised,
    required this.surfaceSolid,
    required this.azure,
    required this.azureBright,
    required this.azureDeep,
    required this.cyan,
    required this.cyanBright,
    required this.violet,
    required this.violetLight,
    required this.glassBg,
    required this.glassBgStrong,
    required this.glassBgHover,
    required this.glassStroke,
    required this.glassStrokeStrong,
    required this.divider,
    required this.glassTintAzure,
    required this.glassTintCyan,
    required this.textStrong,
    required this.textBody,
    required this.textMuted,
    required this.textFaint,
    required this.textOnAccent,
    required this.success,
    required this.successSoft,
    required this.warning,
    required this.warningSoft,
    required this.error,
    required this.errorSoft,
    required this.infoSoft,
    required this.violetSoft,
    required this.auroraBase,
    required this.auroraAzure,
    required this.auroraCyan,
    required this.auroraViolet,
    required this.cardShadow,
    required this.navGlass,
  });

  static const dark = AppPalette(
    pageVoid: Color(0xFF05070F),
    canvas: Color(0xFF080B16),
    canvasRaised: Color(0xFF0B0F1D),
    surfaceSolid: Color(0xFF11172A),
    azure: Color(0xFF2E8BFF),
    azureBright: Color(0xFF3D86FF),
    azureDeep: Color(0xFF1857B4),
    cyan: Color(0xFF22D3EE),
    cyanBright: Color(0xFF34DFE0),
    violet: Color(0xFF7C5CFF),
    violetLight: Color(0xFF957CFF),
    glassBg: Color(0x0EFFFFFF),
    glassBgStrong: Color(0x16FFFFFF),
    glassBgHover: Color(0x1AFFFFFF),
    glassStroke: Color(0x1EFFFFFF),
    glassStrokeStrong: Color(0x33FFFFFF),
    divider: Color(0x12FFFFFF),
    glassTintAzure: Color(0x242E8BFF),
    glassTintCyan: Color(0x1E22D3EE),
    textStrong: Color(0xFFF4F7FF),
    textBody: Color(0xFFC4CDE0),
    textMuted: Color(0xFF8E9BBA),
    textFaint: Color(0xFF5D6885),
    textOnAccent: Color(0xFF04122B),
    success: Color(0xFF16CF8A),
    successSoft: Color(0x2916CF8A),
    warning: Color(0xFFFFB627),
    warningSoft: Color(0x29FFB627),
    error: Color(0xFFFA5063),
    errorSoft: Color(0x29FA5063),
    infoSoft: Color(0x292E8BFF),
    violetSoft: Color(0x297C5CFF),
    auroraBase: Color(0xFF080B16),
    auroraAzure: Color(0x472E8BFF),
    auroraCyan: Color(0x3322D3EE),
    auroraViolet: Color(0x387C5CFF),
    cardShadow: Color(0x00000000),
    navGlass: Color(0x8C080B16),
  );

  static const light = AppPalette(
    pageVoid: Color(0xFFE6ECF6),
    canvas: Color(0xFFF2F5FB),
    canvasRaised: Color(0xFFFCFDFF),
    surfaceSolid: Color(0xFFFFFFFF),
    azure: Color(0xFF1667DD),
    azureBright: Color(0xFF2E82F5),
    azureDeep: Color(0xFF0E4AA8),
    cyan: Color(0xFF0C8FA3),
    cyanBright: Color(0xFF12B5C9),
    violet: Color(0xFF6B47EE),
    violetLight: Color(0xFF8A6DF7),
    glassBg: Color(0x8CFFFFFF),
    glassBgStrong: Color(0xB8FFFFFF),
    glassBgHover: Color(0xD6FFFFFF),
    glassStroke: Color(0x14101B2D),
    glassStrokeStrong: Color(0x24101B2D),
    divider: Color(0x12101B2D),
    glassTintAzure: Color(0x1F2E8BFF),
    glassTintCyan: Color(0x2422D3EE),
    textStrong: Color(0xFF0C1830),
    textBody: Color(0xFF33405C),
    textMuted: Color(0xFF5C6B8A),
    textFaint: Color(0xFF737F99),
    textOnAccent: Color(0xFFFFFFFF),
    success: Color(0xFF0C8F5A),
    successSoft: Color(0x240C8F5A),
    warning: Color(0xFFA15F00),
    warningSoft: Color(0x2EF5A300),
    error: Color(0xFFD62839),
    errorSoft: Color(0x1FD62839),
    infoSoft: Color(0x1F2E8BFF),
    violetSoft: Color(0x1F6B47EE),
    auroraBase: Color(0xFFF2F5FB),
    auroraAzure: Color(0x242E8BFF),
    auroraCyan: Color(0x1F22D3EE),
    auroraViolet: Color(0x1F7C5CFF),
    cardShadow: Color(0x1A101B2D),
    navGlass: Color(0xD0FFFFFF),
  );

  @override
  AppPalette copyWith({
    Color? pageVoid,
    Color? canvas,
    Color? canvasRaised,
    Color? surfaceSolid,
    Color? azure,
    Color? azureBright,
    Color? azureDeep,
    Color? cyan,
    Color? cyanBright,
    Color? violet,
    Color? violetLight,
    Color? glassBg,
    Color? glassBgStrong,
    Color? glassBgHover,
    Color? glassStroke,
    Color? glassStrokeStrong,
    Color? divider,
    Color? glassTintAzure,
    Color? glassTintCyan,
    Color? textStrong,
    Color? textBody,
    Color? textMuted,
    Color? textFaint,
    Color? textOnAccent,
    Color? success,
    Color? successSoft,
    Color? warning,
    Color? warningSoft,
    Color? error,
    Color? errorSoft,
    Color? infoSoft,
    Color? violetSoft,
    Color? auroraBase,
    Color? auroraAzure,
    Color? auroraCyan,
    Color? auroraViolet,
    Color? cardShadow,
    Color? navGlass,
  }) => AppPalette(
    pageVoid: pageVoid ?? this.pageVoid,
    canvas: canvas ?? this.canvas,
    canvasRaised: canvasRaised ?? this.canvasRaised,
    surfaceSolid: surfaceSolid ?? this.surfaceSolid,
    azure: azure ?? this.azure,
    azureBright: azureBright ?? this.azureBright,
    azureDeep: azureDeep ?? this.azureDeep,
    cyan: cyan ?? this.cyan,
    cyanBright: cyanBright ?? this.cyanBright,
    violet: violet ?? this.violet,
    violetLight: violetLight ?? this.violetLight,
    glassBg: glassBg ?? this.glassBg,
    glassBgStrong: glassBgStrong ?? this.glassBgStrong,
    glassBgHover: glassBgHover ?? this.glassBgHover,
    glassStroke: glassStroke ?? this.glassStroke,
    glassStrokeStrong: glassStrokeStrong ?? this.glassStrokeStrong,
    divider: divider ?? this.divider,
    glassTintAzure: glassTintAzure ?? this.glassTintAzure,
    glassTintCyan: glassTintCyan ?? this.glassTintCyan,
    textStrong: textStrong ?? this.textStrong,
    textBody: textBody ?? this.textBody,
    textMuted: textMuted ?? this.textMuted,
    textFaint: textFaint ?? this.textFaint,
    textOnAccent: textOnAccent ?? this.textOnAccent,
    success: success ?? this.success,
    successSoft: successSoft ?? this.successSoft,
    warning: warning ?? this.warning,
    warningSoft: warningSoft ?? this.warningSoft,
    error: error ?? this.error,
    errorSoft: errorSoft ?? this.errorSoft,
    infoSoft: infoSoft ?? this.infoSoft,
    violetSoft: violetSoft ?? this.violetSoft,
    auroraBase: auroraBase ?? this.auroraBase,
    auroraAzure: auroraAzure ?? this.auroraAzure,
    auroraCyan: auroraCyan ?? this.auroraCyan,
    auroraViolet: auroraViolet ?? this.auroraViolet,
    cardShadow: cardShadow ?? this.cardShadow,
    navGlass: navGlass ?? this.navGlass,
  );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      pageVoid: Color.lerp(pageVoid, other.pageVoid, t)!,
      canvas: Color.lerp(canvas, other.canvas, t)!,
      canvasRaised: Color.lerp(canvasRaised, other.canvasRaised, t)!,
      surfaceSolid: Color.lerp(surfaceSolid, other.surfaceSolid, t)!,
      azure: Color.lerp(azure, other.azure, t)!,
      azureBright: Color.lerp(azureBright, other.azureBright, t)!,
      azureDeep: Color.lerp(azureDeep, other.azureDeep, t)!,
      cyan: Color.lerp(cyan, other.cyan, t)!,
      cyanBright: Color.lerp(cyanBright, other.cyanBright, t)!,
      violet: Color.lerp(violet, other.violet, t)!,
      violetLight: Color.lerp(violetLight, other.violetLight, t)!,
      glassBg: Color.lerp(glassBg, other.glassBg, t)!,
      glassBgStrong: Color.lerp(glassBgStrong, other.glassBgStrong, t)!,
      glassBgHover: Color.lerp(glassBgHover, other.glassBgHover, t)!,
      glassStroke: Color.lerp(glassStroke, other.glassStroke, t)!,
      glassStrokeStrong: Color.lerp(
        glassStrokeStrong,
        other.glassStrokeStrong,
        t,
      )!,
      divider: Color.lerp(divider, other.divider, t)!,
      glassTintAzure: Color.lerp(glassTintAzure, other.glassTintAzure, t)!,
      glassTintCyan: Color.lerp(glassTintCyan, other.glassTintCyan, t)!,
      textStrong: Color.lerp(textStrong, other.textStrong, t)!,
      textBody: Color.lerp(textBody, other.textBody, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      textFaint: Color.lerp(textFaint, other.textFaint, t)!,
      textOnAccent: Color.lerp(textOnAccent, other.textOnAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      successSoft: Color.lerp(successSoft, other.successSoft, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      warningSoft: Color.lerp(warningSoft, other.warningSoft, t)!,
      error: Color.lerp(error, other.error, t)!,
      errorSoft: Color.lerp(errorSoft, other.errorSoft, t)!,
      infoSoft: Color.lerp(infoSoft, other.infoSoft, t)!,
      violetSoft: Color.lerp(violetSoft, other.violetSoft, t)!,
      auroraBase: Color.lerp(auroraBase, other.auroraBase, t)!,
      auroraAzure: Color.lerp(auroraAzure, other.auroraAzure, t)!,
      auroraCyan: Color.lerp(auroraCyan, other.auroraCyan, t)!,
      auroraViolet: Color.lerp(auroraViolet, other.auroraViolet, t)!,
      cardShadow: Color.lerp(cardShadow, other.cardShadow, t)!,
      navGlass: Color.lerp(navGlass, other.navGlass, t)!,
    );
  }
}

extension PaletteX on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}
