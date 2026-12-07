import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zhot/services/biometric_vault_service.dart';

/// Manages Settings-controlled full App Lock (salted SHA-256 4-digit PIN +
/// optional Fingerprint/Face Unlock via `local_auth`).
class AppLockService {
  AppLockService({BiometricVaultService? biometricService})
      : _biometricService = biometricService ?? BiometricVaultService();

  static const String _enabledKey = 'zhot_app_lock_enabled';
  static const String _biometricKey = 'zhot_app_lock_biometric';
  static const String _pinHashKey = 'zhot_app_lock_pin_hash';
  static const String _timeoutKey = 'zhot_app_lock_timeout_sec';
  static const String _salt = 'zhot_thephylax_pin_v1_salt';

  final BiometricVaultService _biometricService;

  static String hashPin(String pin) {
    final bytes = utf8.encode('$_salt:$pin');
    return sha256.convert(bytes).toString();
  }

  static bool isValidPinFormat(String pin) =>
      RegExp(r'^\d{4}$').hasMatch(pin);

  Future<({bool enabled, bool biometricEnabled, int timeoutSeconds})>
      loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final hasHash = (prefs.getString(_pinHashKey) ?? '').isNotEmpty;
    final enabled = hasHash && (prefs.getBool(_enabledKey) ?? false);
    final biometricEnabled = prefs.getBool(_biometricKey) ?? true;
    final timeoutSeconds = prefs.getInt(_timeoutKey) ?? 0;
    return (
      enabled: enabled,
      biometricEnabled: biometricEnabled,
      timeoutSeconds: timeoutSeconds,
    );
  }

  Future<void> enableWithPin(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must be exactly 4 digits');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, hashPin(pin));
    await prefs.setBool(_enabledKey, true);
  }

  Future<void> updatePin(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must be exactly 4 digits');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinHashKey, hashPin(pin));
  }

  Future<bool> verifyPin(String pin) async {
    if (!isValidPinFormat(pin)) return false;
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pinHashKey);
    if (stored == null || stored.isEmpty) return false;
    return stored == hashPin(pin);
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_biometricKey, enabled);
  }

  Future<void> setTimeoutSeconds(int seconds) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_timeoutKey, seconds);
  }

  Future<void> disableAppLock() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, false);
    await prefs.remove(_pinHashKey);
  }

  Future<bool> isBiometricAvailable() =>
      _biometricService.isDeviceAuthAvailable();

  Future<bool> authenticateBiometric() => _biometricService.authenticate(
        reason: 'Unlock Zhot with Fingerprint or Face',
      );
}
