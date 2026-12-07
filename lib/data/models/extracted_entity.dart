import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

enum ActionEntityType {
  otp(
    id: 'otp',
    actionLabel: 'Copy OTP',
    icon: LucideIcons.keyRound,
  ),
  url(
    id: 'url',
    actionLabel: 'Open Link',
    icon: LucideIcons.externalLink,
  ),
  phone(
    id: 'phone',
    actionLabel: 'Call / Copy',
    icon: LucideIcons.phone,
  ),
  email(
    id: 'email',
    actionLabel: 'Copy Email',
    icon: LucideIcons.mail,
  ),
  accountRef(
    id: 'account_ref',
    actionLabel: 'Copy Reference',
    icon: LucideIcons.hash,
  ),
  wifiPassword(
    id: 'wifi_password',
    actionLabel: 'Copy Wi-Fi Pass',
    icon: LucideIcons.wifi,
  );

  const ActionEntityType({
    required this.id,
    required this.actionLabel,
    required this.icon,
  });

  final String id;
  final String actionLabel;
  final IconData icon;

  static ActionEntityType fromId(String id) {
    for (final value in values) {
      if (value.id == id) return value;
    }
    return ActionEntityType.accountRef;
  }
}

@immutable
class ExtractedEntity {
  const ExtractedEntity({
    required this.type,
    required this.value,
    this.displayLabel,
  });

  final ActionEntityType type;
  final String value;
  final String? displayLabel;

  String get title => displayLabel ?? type.actionLabel;

  Map<String, dynamic> toJson() => {
        'type': type.id,
        'value': value,
        if (displayLabel != null) 'displayLabel': displayLabel,
      };

  factory ExtractedEntity.fromJson(Map<String, dynamic> json) {
    return ExtractedEntity(
      type: ActionEntityType.fromId(json['type'] as String? ?? ''),
      value: json['value'] as String? ?? '',
      displayLabel: json['displayLabel'] as String?,
    );
  }

  static String encodeList(List<ExtractedEntity> entities) =>
      jsonEncode(entities.map((e) => e.toJson()).toList(growable: false));

  static List<ExtractedEntity> decodeList(String raw) {
    if (raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ExtractedEntity.fromJson)
          .where((e) => e.value.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  @override
  bool operator ==(Object other) {
    return other is ExtractedEntity &&
        other.type == type &&
        other.value == value;
  }

  @override
  int get hashCode => Object.hash(type, value);
}
