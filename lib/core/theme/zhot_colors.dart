import 'package:flutter/material.dart';

/// Soft UI Evolution color palette for Zhot.
/// Strictly matte neutrals, deep obsidian contrast, muted slate/sage accents.
/// Zero neon or glowing colors.
@immutable
class ZhotPalette extends ThemeExtension<ZhotPalette> {
  const ZhotPalette({
    required this.canvas,
    required this.headerCard,
    required this.card,
    required this.cardSubtle,
    required this.obsidian,
    required this.obsidianControl,
    required this.obsidianCenterAction,
    required this.obsidianCenterIcon,
    required this.textPrimary,
    required this.textSecondary,
    required this.textOnObsidian,
    required this.border,
    required this.accentSlate,
    required this.accentSage,
    required this.accentSageSoft,
    required this.accentDanger,
    required this.accentDangerSoft,
    required this.iconButtonFill,
  });

  final Color canvas;
  final Color headerCard;
  final Color card;
  final Color cardSubtle;
  final Color obsidian;
  final Color obsidianControl;
  final Color obsidianCenterAction;
  final Color obsidianCenterIcon;
  final Color textPrimary;
  final Color textSecondary;
  final Color textOnObsidian;
  final Color border;
  final Color accentSlate;
  final Color accentSage;
  final Color accentSageSoft;
  final Color accentDanger;
  final Color accentDangerSoft;
  final Color iconButtonFill;

  static const light = ZhotPalette(
    canvas: Color(0xFFF1F2F4),
    headerCard: Color(0xFFE3E5EC),
    card: Color(0xFFFFFFFF),
    cardSubtle: Color(0xFFEAECEF),
    obsidian: Color(0xFF0D0E10),
    obsidianControl: Color(0xFF3E4148),
    obsidianCenterAction: Color(0xFFE3E5EC),
    obsidianCenterIcon: Color(0xFF111315),
    textPrimary: Color(0xFF0F1115),
    textSecondary: Color(0xFF6B707A),
    textOnObsidian: Color(0xFFF4F5F7),
    border: Color(0xFFE1E3E8),
    accentSlate: Color(0xFF4E6072),
    accentSage: Color(0xFF5D8A3C),
    accentSageSoft: Color(0xFFE7EFE1),
    accentDanger: Color(0xFFB54848),
    accentDangerSoft: Color(0xFFF5E6E6),
    iconButtonFill: Color(0xFFEEEFF4),
  );

  static const dark = ZhotPalette(
    canvas: Color(0xFF111315),
    headerCard: Color(0xFF1C1F24),
    card: Color(0xFF181A1F),
    cardSubtle: Color(0xFF22252C),
    obsidian: Color(0xFF08090A),
    obsidianControl: Color(0xFF2A2D35),
    obsidianCenterAction: Color(0xFFE3E5EC),
    obsidianCenterIcon: Color(0xFF111315),
    textPrimary: Color(0xFFF1F2F4),
    textSecondary: Color(0xFF989DA8),
    textOnObsidian: Color(0xFFF1F2F4),
    border: Color(0xFF282C34),
    accentSlate: Color(0xFF7B90A6),
    accentSage: Color(0xFF75A353),
    accentSageSoft: Color(0xFF1E2B1A),
    accentDanger: Color(0xFFCF6666),
    accentDangerSoft: Color(0xFF2E1B1B),
    iconButtonFill: Color(0xFF272B33),
  );

  @override
  ZhotPalette copyWith({
    Color? canvas,
    Color? headerCard,
    Color? card,
    Color? cardSubtle,
    Color? obsidian,
    Color? obsidianControl,
    Color? obsidianCenterAction,
    Color? obsidianCenterIcon,
    Color? textPrimary,
    Color? textSecondary,
    Color? textOnObsidian,
    Color? border,
    Color? accentSlate,
    Color? accentSage,
    Color? accentSageSoft,
    Color? accentDanger,
    Color? accentDangerSoft,
    Color? iconButtonFill,
  }) {
    return ZhotPalette(
      canvas: canvas ?? this.canvas,
      headerCard: headerCard ?? this.headerCard,
      card: card ?? this.card,
      cardSubtle: cardSubtle ?? this.cardSubtle,
      obsidian: obsidian ?? this.obsidian,
      obsidianControl: obsidianControl ?? this.obsidianControl,
      obsidianCenterAction: obsidianCenterAction ?? this.obsidianCenterAction,
      obsidianCenterIcon: obsidianCenterIcon ?? this.obsidianCenterIcon,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textOnObsidian: textOnObsidian ?? this.textOnObsidian,
      border: border ?? this.border,
      accentSlate: accentSlate ?? this.accentSlate,
      accentSage: accentSage ?? this.accentSage,
      accentSageSoft: accentSageSoft ?? this.accentSageSoft,
      accentDanger: accentDanger ?? this.accentDanger,
      accentDangerSoft: accentDangerSoft ?? this.accentDangerSoft,
      iconButtonFill: iconButtonFill ?? this.iconButtonFill,
    );
  }

  @override
  ZhotPalette lerp(ThemeExtension<ZhotPalette>? other, double t) {
    if (other is! ZhotPalette) return this;
    return ZhotPalette(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      headerCard: Color.lerp(headerCard, other.headerCard, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardSubtle: Color.lerp(cardSubtle, other.cardSubtle, t)!,
      obsidian: Color.lerp(obsidian, other.obsidian, t)!,
      obsidianControl: Color.lerp(obsidianControl, other.obsidianControl, t)!,
      obsidianCenterAction: Color.lerp(
        obsidianCenterAction,
        other.obsidianCenterAction,
        t,
      )!,
      obsidianCenterIcon: Color.lerp(
        obsidianCenterIcon,
        other.obsidianCenterIcon,
        t,
      )!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textOnObsidian: Color.lerp(textOnObsidian, other.textOnObsidian, t)!,
      border: Color.lerp(border, other.border, t)!,
      accentSlate: Color.lerp(accentSlate, other.accentSlate, t)!,
      accentSage: Color.lerp(accentSage, other.accentSage, t)!,
      accentSageSoft: Color.lerp(accentSageSoft, other.accentSageSoft, t)!,
      accentDanger: Color.lerp(accentDanger, other.accentDanger, t)!,
      accentDangerSoft: Color.lerp(
        accentDangerSoft,
        other.accentDangerSoft,
        t,
      )!,
      iconButtonFill: Color.lerp(iconButtonFill, other.iconButtonFill, t)!,
    );
  }
}

extension ZhotThemeContext on BuildContext {
  ZhotPalette get palette =>
      Theme.of(this).extension<ZhotPalette>() ?? ZhotPalette.light;
}
