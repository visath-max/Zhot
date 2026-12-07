import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

/// Wraps `local_auth` to protect Zhot's Private Vault with Fingerprint,
/// Face Unlock, or Device PIN/Pattern fallback.
class BiometricVaultService {
  BiometricVaultService({LocalAuthentication? auth})
      : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  Future<bool> isDeviceAuthAvailable() async {
    try {
      final supported = await _auth.isDeviceSupported();
      final canBiometric = await _auth.canCheckBiometrics;
      return supported || canBiometric;
    } catch (e) {
      debugPrint('Biometric availability check error: $e');
      return false;
    }
  }

  Future<bool> authenticate({
    String reason = 'Authenticate to access Zhot Private Vault',
  }) async {
    try {
      final available = await isDeviceAuthAvailable();
      if (!available) return true; // Gracefully allow on devices with no lock screen

      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('Biometric authentication failed: $e');
      return false;
    }
  }
}
