import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Smart offline buckets automatically assigned by the deterministic classifier.
/// Zero emojis — every category pairs with a clean monochrome Lucide icon.
enum ScreenshotCategory {
  all(
    id: 'all',
    label: 'All Shots',
    shortLabel: 'All',
    icon: LucideIcons.layoutGrid,
  ),
  payments(
    id: 'payments',
    label: 'Payments',
    shortLabel: 'Payments',
    icon: LucideIcons.receiptText,
  ),
  otps(
    id: 'otps',
    label: 'OTPs & Codes',
    shortLabel: 'OTPs',
    icon: LucideIcons.shieldCheck,
  ),
  links(
    id: 'links',
    label: 'Links & Shop',
    shortLabel: 'Links',
    icon: LucideIcons.link2,
  ),
  contacts(
    id: 'contacts',
    label: 'Contacts & Wi-Fi',
    shortLabel: 'Contacts',
    icon: LucideIcons.contactRound,
  ),
  notes(
    id: 'notes',
    label: 'Study & Notes',
    shortLabel: 'Notes',
    icon: LucideIcons.fileText,
  ),
  visual(
    id: 'visual',
    label: 'Visuals',
    shortLabel: 'Visuals',
    icon: LucideIcons.image,
  );

  const ScreenshotCategory({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.icon,
  });

  final String id;
  final String label;
  final String shortLabel;
  final IconData icon;

  /// All concrete buckets stored in the database (excluding the virtual 'all').
  static List<ScreenshotCategory> get concreteValues =>
      values.where((c) => c != ScreenshotCategory.all).toList(growable: false);

  static ScreenshotCategory fromId(String id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return ScreenshotCategory.visual;
  }
}
