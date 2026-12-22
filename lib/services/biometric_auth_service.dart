import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Availability status of native biometric authentication on the current device.
enum BiometricAvailability {
  available,
  noHardware,
  notEnrolled,
  temporarilyUnavailable,
  unavailable,
}

/// Destination decided during app startup based on Supabase session and biometric preference.
enum StartupDestination {
  /// No valid Supabase session exists; send user to login/choice flow.
  unauthenticated,

  /// Valid Supabase session exists and biometric lock is disabled; go straight to dashboard.
  dashboard,

  /// Valid Supabase session exists and biometric lock is enabled; require biometric unlock first.
  biometricLock,
}

/// Outcome category returned by biometric authentication attempts.
enum BiometricAuthStatus {
  success,
  failed,
  canceled,
  notAvailable,
  notEnrolled,
  lockedOut,
  temporaryLockout,
  error,
}

/// Result of prompting the user for native biometric authentication.
class BiometricAuthOutcome {
  final BiometricAuthStatus status;
  final String message;

  const BiometricAuthOutcome({
    required this.status,
    required this.message,
  });

  bool get isSuccess => status == BiometricAuthStatus.success;
}

/// Result of unlocking an existing retained Supabase session with biometrics.
class BiometricSessionUnlockResult {
  final bool unlocked;
  final bool sessionExpired;
  final bool biometricChanged;
  final BiometricAuthStatus status;
  final String message;

  const BiometricSessionUnlockResult({
    required this.unlocked,
    required this.status,
    required this.message,
    this.sessionExpired = false,
    this.biometricChanged = false,
  });
}

/// Minimal abstraction over `FlutterSecureStorage` so tests can verify
/// biometric preference and user-binding behavior without platform channels.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class _FlutterSecureStorageAdapter implements SecureKeyValueStore {
  final FlutterSecureStorage _storage;

  _FlutterSecureStorageAdapter(this._storage);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Minimal abstraction over `LocalAuthentication` to enable deterministic
/// unit and widget tests for hardware, enrollment, lockout, and cancellation.
abstract class BiometricPromptAdapter {
  Future<bool> canCheckBiometrics();
  Future<bool> isDeviceSupported();
  Future<List<BiometricType>> getAvailableBiometrics();
  Future<bool> authenticate({
    required String localizedReason,
    required bool biometricOnly,
    required bool sensitiveTransaction,
    required bool persistAcrossBackgrounding,
  });
}

class _LocalAuthAdapter implements BiometricPromptAdapter {
  final LocalAuthentication _localAuth;

  _LocalAuthAdapter(this._localAuth);

  @override
  Future<bool> canCheckBiometrics() => _localAuth.canCheckBiometrics;

  @override
  Future<bool> isDeviceSupported() => _localAuth.isDeviceSupported();

  @override
  Future<List<BiometricType>> getAvailableBiometrics() =>
      _localAuth.getAvailableBiometrics();

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required bool biometricOnly,
    required bool sensitiveTransaction,
    required bool persistAcrossBackgrounding,
  }) {
    return _localAuth.authenticate(
      localizedReason: localizedReason,
      biometricOnly: biometricOnly,
      sensitiveTransaction: sensitiveTransaction,
      persistAcrossBackgrounding: persistAcrossBackgrounding,
    );
  }
}

/// Coordinates native fingerprint/biometric verification (`local_auth`) and
/// encrypted preference persistence (`flutter_secure_storage`) around the
/// existing Supabase session without storing passwords or biometric templates.
class BiometricAuthService {
  static final BiometricAuthService instance = BiometricAuthService();

  static const String _enabledPrefix = 'setmefit_biometric_enabled_';
  static const String _snapshotPrefix = 'setmefit_biometric_snapshot_';
  static const String _activeUserKey = 'setmefit_biometric_active_uid';

  final BiometricPromptAdapter _prompt;
  final SecureKeyValueStore _store;
  final SupabaseClient? _supabaseOverride;
  final Session? Function()? _sessionReaderOverride;
  final Future<Session?> Function()? _sessionRefresherOverride;
  final Future<void> Function()? _signOutOverride;

  bool _isAuthenticating = false;

  BiometricAuthService({
    BiometricPromptAdapter? promptAdapter,
    SecureKeyValueStore? secureStore,
    SupabaseClient? supabaseClient,
    Session? Function()? sessionReader,
    Future<Session?> Function()? sessionRefresher,
    Future<void> Function()? signOutHandler,
  })  : _prompt = promptAdapter ?? _LocalAuthAdapter(LocalAuthentication()),
        _store = secureStore ??
            _FlutterSecureStorageAdapter(const FlutterSecureStorage()),
        _supabaseOverride = supabaseClient,
        _sessionReaderOverride = sessionReader,
        _sessionRefresherOverride = sessionRefresher,
        _signOutOverride = signOutHandler;

  bool get isAuthenticating => _isAuthenticating;

  SupabaseClient get _supabase => _supabaseOverride ?? Supabase.instance.client;

  Session? get _currentSession {
    if (_sessionReaderOverride != null) {
      return _sessionReaderOverride();
    }
    try {
      return _supabase.auth.currentSession;
    } catch (_) {
      return null;
    }
  }

  /// Checks whether the device supports biometrics and has fingerprints (or Face ID/Touch ID) enrolled.
  Future<BiometricAvailability> checkBiometricAvailability() async {
    try {
      final canCheck = await _prompt.canCheckBiometrics();
      final isSupported = await _prompt.isDeviceSupported();
      if (!canCheck && !isSupported) {
        return BiometricAvailability.noHardware;
      }

      final enrolled = await _prompt.getAvailableBiometrics();
      if (enrolled.isEmpty) {
        return canCheck
            ? BiometricAvailability.notEnrolled
            : BiometricAvailability.noHardware;
      }

      return BiometricAvailability.available;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.noBiometricHardware =>
          BiometricAvailability.noHardware,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet =>
          BiometricAvailability.notEnrolled,
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          BiometricAvailability.temporarilyUnavailable,
        _ => BiometricAvailability.unavailable,
      };
    } on MissingPluginException {
      return BiometricAvailability.unavailable;
    } on PlatformException {
      return BiometricAvailability.unavailable;
    } catch (e) {
      debugPrint('Biometric availability check error: $e');
      return BiometricAvailability.unavailable;
    }
  }

  Future<bool> hasEnrolledBiometrics() async {
    return (await checkBiometricAvailability()) ==
        BiometricAvailability.available;
  }

  String availabilityDescription(BiometricAvailability availability) {
    return switch (availability) {
      BiometricAvailability.available => 'Available on this device',
      BiometricAvailability.noHardware =>
        'Not available on this device hardware',
      BiometricAvailability.notEnrolled =>
        'No fingerprint registered on device',
      BiometricAvailability.temporarilyUnavailable =>
        'Biometric sensor temporarily unavailable',
      BiometricAvailability.unavailable =>
        'Biometric authentication unavailable',
    };
  }

  /// Triggers the native biometric prompt and maps all device responses/errors
  /// into user-friendly outcomes.
  Future<BiometricAuthOutcome> authenticate({
    String localizedReason = 'Scan your fingerprint to authenticate',
    bool allowDeviceCredentialFallback = true,
  }) async {
    final availability = await checkBiometricAvailability();
    if (availability == BiometricAvailability.noHardware ||
        availability == BiometricAvailability.unavailable) {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.notAvailable,
        message: 'Fingerprint authentication is not available on this device.',
      );
    }
    if (availability == BiometricAvailability.temporarilyUnavailable) {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.notAvailable,
        message:
            'Fingerprint sensor is temporarily unavailable. Please try again later.',
      );
    }
    if (availability == BiometricAvailability.notEnrolled) {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.notEnrolled,
        message:
            'No fingerprint is registered on this device. Please add one in device settings.',
      );
    }

    _isAuthenticating = true;
    try {
      final verified = await _prompt.authenticate(
        localizedReason: localizedReason,
        biometricOnly: true,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );

      if (verified) {
        return const BiometricAuthOutcome(
          status: BiometricAuthStatus.success,
          message: 'Fingerprint verified successfully.',
        );
      }
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.failed,
        message: 'Fingerprint not recognized. Please try again.',
      );
    } on LocalAuthException catch (e) {
      if ((e.code == LocalAuthExceptionCode.userRequestedFallback ||
              e.code == LocalAuthExceptionCode.biometricLockout) &&
          allowDeviceCredentialFallback &&
          await _safeIsDeviceSupported()) {
        return _authenticateWithDeviceCredentialFallback();
      }
      return _mapLocalAuthException(e);
    } on MissingPluginException {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.notAvailable,
        message: 'Biometric authentication is not supported in this runtime.',
      );
    } on PlatformException catch (e) {
      debugPrint('Biometric PlatformException: $e');
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.error,
        message: 'Could not complete biometric verification. Please try again.',
      );
    } catch (e) {
      debugPrint('Unexpected biometric auth error: $e');
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.error,
        message: 'Biometric verification failed. Please use normal login.',
      );
    } finally {
      _isAuthenticating = false;
    }
  }

  Future<bool> _safeIsDeviceSupported() async {
    try {
      return await _prompt.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<BiometricAuthOutcome> _authenticateWithDeviceCredentialFallback() async {
    try {
      final verified = await _prompt.authenticate(
        localizedReason:
            'Use your device PIN, pattern, or passcode to unlock SetMeFit',
        biometricOnly: false,
        sensitiveTransaction: true,
        persistAcrossBackgrounding: true,
      );
      if (verified) {
        return const BiometricAuthOutcome(
          status: BiometricAuthStatus.success,
          message: 'Device credential verified successfully.',
        );
      }
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.failed,
        message: 'Authentication failed. Please try again.',
      );
    } on LocalAuthException catch (e) {
      return _mapLocalAuthException(e);
    } catch (_) {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.error,
        message: 'Fallback authentication failed. Please log in manually.',
      );
    }
  }

  BiometricAuthOutcome _mapLocalAuthException(LocalAuthException e) {
    return switch (e.code) {
      LocalAuthExceptionCode.userCanceled ||
      LocalAuthExceptionCode.systemCanceled =>
        const BiometricAuthOutcome(
          status: BiometricAuthStatus.canceled,
          message: 'Fingerprint authentication was canceled.',
        ),
      LocalAuthExceptionCode.timeout => const BiometricAuthOutcome(
          status: BiometricAuthStatus.canceled,
          message: 'Fingerprint prompt timed out. Please try again.',
        ),
      LocalAuthExceptionCode.temporaryLockout => const BiometricAuthOutcome(
          status: BiometricAuthStatus.temporaryLockout,
          message:
              'Too many unsuccessful attempts. Wait a few seconds and try again.',
        ),
      LocalAuthExceptionCode.biometricLockout => const BiometricAuthOutcome(
          status: BiometricAuthStatus.lockedOut,
          message:
              'Fingerprint unlock is locked after too many attempts. Please unlock your device or log in manually.',
        ),
      LocalAuthExceptionCode.noBiometricsEnrolled ||
      LocalAuthExceptionCode.noCredentialsSet =>
        const BiometricAuthOutcome(
          status: BiometricAuthStatus.notEnrolled,
          message:
              'No fingerprint is registered on this device. Please add one in device settings.',
        ),
      LocalAuthExceptionCode.noBiometricHardware => const BiometricAuthOutcome(
          status: BiometricAuthStatus.notAvailable,
          message: 'Fingerprint authentication is not supported on this device.',
        ),
      LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
        const BiometricAuthOutcome(
          status: BiometricAuthStatus.notAvailable,
          message:
              'Fingerprint sensor is temporarily unavailable. Please try again later.',
        ),
      LocalAuthExceptionCode.authInProgress => const BiometricAuthOutcome(
          status: BiometricAuthStatus.error,
          message: 'A biometric prompt is already in progress.',
        ),
      _ => const BiometricAuthOutcome(
          status: BiometricAuthStatus.error,
          message:
              'Unable to verify fingerprint right now. Please use normal login.',
        ),
    };
  }

  Future<String> _readBiometricSnapshot() async {
    try {
      final list = await _prompt.getAvailableBiometrics();
      final names = list.map((b) => b.name).toList()..sort();
      return names.join(',');
    } catch (_) {
      return '';
    }
  }

  Future<bool> isEnabledForUser(String userId) async {
    if (userId.isEmpty) return false;
    try {
      return (await _store.read('$_enabledPrefix$userId')) == 'true';
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabledForCurrentUser() async {
    final session = _currentSession;
    if (session == null) return false;
    final activeUid = await getActiveBiometricUserId();
    if (activeUid != session.user.id) return false;
    return isEnabledForUser(session.user.id);
  }

  Future<String?> getActiveBiometricUserId() async {
    try {
      return await _store.read(_activeUserKey);
    } catch (_) {
      return null;
    }
  }

  /// Verifies fingerprint via native OS prompt before enabling biometric unlock
  /// for the currently authenticated Supabase user.
  Future<BiometricAuthOutcome> enableForCurrentUser() async {
    final session = _currentSession;
    if (session == null) {
      return const BiometricAuthOutcome(
        status: BiometricAuthStatus.notAvailable,
        message: 'Please log in before enabling fingerprint authentication.',
      );
    }

    final outcome = await authenticate(
      localizedReason:
          'Verify your fingerprint to enable biometric unlock for SetMeFit',
      allowDeviceCredentialFallback: false,
    );
    if (!outcome.isSuccess) {
      return outcome;
    }

    final uid = session.user.id;
    final snapshot = await _readBiometricSnapshot();
    await _store.write('$_enabledPrefix$uid', 'true');
    await _store.write(_activeUserKey, uid);
    if (snapshot.isNotEmpty) {
      await _store.write('$_snapshotPrefix$uid', snapshot);
    }
    return outcome;
  }

  Future<void> disableForUser(String userId) async {
    if (userId.isEmpty) return;
    try {
      await _store.delete('$_enabledPrefix$userId');
      await _store.delete('$_snapshotPrefix$userId');
      final activeUid = await getActiveBiometricUserId();
      if (activeUid == userId) {
        await _store.delete(_activeUserKey);
      }
    } catch (e) {
      debugPrint('Failed disabling biometric preference: $e');
    }
  }

  Future<void> disableForCurrentUser() async {
    final session = _currentSession;
    if (session != null) {
      await disableForUser(session.user.id);
    } else {
      await _safeDelete(_activeUserKey);
    }
  }

  Future<void> _safeDelete(String key) async {
    try {
      await _store.delete(key);
    } catch (_) {}
  }

  /// Synchronizes active biometric binding when a user signs in via credentials,
  /// OTP, Google, or SignUp so another account never inherits a prior user's lock.
  Future<void> onUserAuthenticated(String userId) async {
    if (userId.isEmpty) return;
    final enabled = await isEnabledForUser(userId);
    if (enabled && await hasEnrolledBiometrics()) {
      await _store.write(_activeUserKey, userId);
    } else {
      await _safeDelete(_activeUserKey);
    }
  }

  /// Clears retained biometric session binding and preference on logout so
  /// fingerprint login cannot re-open the logged-out account.
  Future<void> onUserLogout() async {
    final activeUid = await getActiveBiometricUserId();
    final sessionUid = _currentSession?.user.id;
    if (activeUid != null && activeUid.isNotEmpty) {
      await disableForUser(activeUid);
    }
    if (sessionUid != null && sessionUid.isNotEmpty && sessionUid != activeUid) {
      await disableForUser(sessionUid);
    }
    await _safeDelete(_activeUserKey);
  }

  /// Resolves the app startup destination strictly separating Supabase auth state
  /// from the biometric unlock preference:
  /// 1. Check whether a valid (or refreshable) Supabase session exists.
  /// 2. If no valid session exists -> [StartupDestination.unauthenticated].
  /// 3. If valid session exists & biometric is disabled -> [StartupDestination.dashboard].
  /// 4. If valid session exists & biometric is enabled -> [StartupDestination.biometricLock].
  Future<StartupDestination> resolveStartupState() async {
    var session = _currentSession;
    if (session == null) {
      return StartupDestination.unauthenticated;
    }

    if (session.isExpired) {
      try {
        final refreshedSession = _sessionRefresherOverride != null
            ? await _sessionRefresherOverride()
            : (await _supabase.auth.refreshSession()).session;
        if (refreshedSession == null || refreshedSession.isExpired) {
          await onUserLogout();
          await _safeSignOut();
          return StartupDestination.unauthenticated;
        }
        session = refreshedSession;
      } on AuthException {
        await onUserLogout();
        await _safeSignOut();
        return StartupDestination.unauthenticated;
      } catch (_) {
        return StartupDestination.unauthenticated;
      }
    }

    final shouldLock = await shouldPromptBiometricUnlockOnLaunch();
    return shouldLock
        ? StartupDestination.biometricLock
        : StartupDestination.dashboard;
  }

  /// Returns true on app launch only when a valid (or refreshable) retained
  /// Supabase session exists AND biometric unlock is enabled for that user.
  Future<bool> shouldPromptBiometricUnlockOnLaunch() async {
    final session = _currentSession;
    if (session == null) return false;
    final uid = session.user.id;
    final activeUid = await getActiveBiometricUserId();
    if (activeUid != uid) return false;
    if (!await isEnabledForUser(uid)) return false;
    return hasEnrolledBiometrics();
  }

  /// Prompts native biometric verification and unlocks/refreshes the existing
  /// retained Supabase session. Never creates a new session independently.
  Future<BiometricSessionUnlockResult> unlockExistingSession({
    bool allowDeviceCredentialFallback = true,
  }) async {
    final availability = await checkBiometricAvailability();
    if (availability == BiometricAvailability.noHardware ||
        availability == BiometricAvailability.unavailable) {
      return const BiometricSessionUnlockResult(
        unlocked: false,
        status: BiometricAuthStatus.notAvailable,
        message: 'Fingerprint authentication is not available on this device.',
      );
    }
    if (availability == BiometricAvailability.temporarilyUnavailable) {
      return const BiometricSessionUnlockResult(
        unlocked: false,
        status: BiometricAuthStatus.notAvailable,
        message:
            'Fingerprint sensor is temporarily unavailable. Please log in normally.',
      );
    }

    final session = _currentSession;
    final activeUid = await getActiveBiometricUserId();

    if (session == null || activeUid == null || activeUid != session.user.id) {
      return const BiometricSessionUnlockResult(
        unlocked: false,
        status: BiometricAuthStatus.notAvailable,
        message:
            'No active session found. Please log in with email, phone, or Google first.',
      );
    }

    final enabled = await isEnabledForUser(session.user.id);
    if (!enabled) {
      return const BiometricSessionUnlockResult(
        unlocked: false,
        status: BiometricAuthStatus.notAvailable,
        message:
            'Fingerprint authentication is not enabled for this account. Enable it in Profile Settings after logging in.',
      );
    }

    if (availability == BiometricAvailability.notEnrolled) {
      await disableForUser(session.user.id);
      return const BiometricSessionUnlockResult(
        unlocked: false,
        biometricChanged: true,
        status: BiometricAuthStatus.notEnrolled,
        message:
            'No fingerprints are currently registered on this device. Please log in normally.',
      );
    }

    // Detect if enrolled biometric configuration was altered after setup.
    final savedSnapshot = await _store.read('$_snapshotPrefix${session.user.id}');
    final currentSnapshot = await _readBiometricSnapshot();
    if (savedSnapshot != null &&
        savedSnapshot.isNotEmpty &&
        currentSnapshot.isEmpty) {
      await disableForUser(session.user.id);
      return const BiometricSessionUnlockResult(
        unlocked: false,
        biometricChanged: true,
        status: BiometricAuthStatus.notEnrolled,
        message:
            'Device biometric settings changed. Please log in manually and re-enable fingerprint unlock.',
      );
    }

    final authOutcome = await authenticate(
      localizedReason: 'Scan your fingerprint to unlock your SetMeFit account',
      allowDeviceCredentialFallback: allowDeviceCredentialFallback,
    );

    if (!authOutcome.isSuccess) {
      return BiometricSessionUnlockResult(
        unlocked: false,
        status: authOutcome.status,
        message: authOutcome.message,
      );
    }

    // Verify retained Supabase session is still valid (refreshing if needed).
    final current = _currentSession;
    if (current == null || current.user.id != activeUid) {
      await onUserLogout();
      return const BiometricSessionUnlockResult(
        unlocked: false,
        sessionExpired: true,
        status: BiometricAuthStatus.error,
        message: 'Your session has expired. Please log in again.',
      );
    }

    if (current.isExpired) {
      try {
        final Session? refreshedSession = _sessionRefresherOverride != null
            ? await _sessionRefresherOverride()
            : (await _supabase.auth.refreshSession()).session;
        if (refreshedSession == null || refreshedSession.isExpired) {
          await onUserLogout();
          await _safeSignOut();
          return const BiometricSessionUnlockResult(
            unlocked: false,
            sessionExpired: true,
            status: BiometricAuthStatus.error,
            message: 'Your session has expired. Please log in again.',
          );
        }
      } on AuthException {
        await onUserLogout();
        await _safeSignOut();
        return const BiometricSessionUnlockResult(
          unlocked: false,
          sessionExpired: true,
          status: BiometricAuthStatus.error,
          message: 'Your session has expired. Please log in again.',
        );
      } catch (_) {
        return const BiometricSessionUnlockResult(
          unlocked: false,
          status: BiometricAuthStatus.error,
          message:
              'Unable to verify your session right now. Check your connection or log in again.',
        );
      }
    }

    return const BiometricSessionUnlockResult(
      unlocked: true,
      status: BiometricAuthStatus.success,
      message: 'Session unlocked.',
    );
  }

  Future<void> _safeSignOut() async {
    try {
      if (_signOutOverride != null) {
        await _signOutOverride();
      } else {
        await _supabase.auth.signOut();
      }
    } catch (_) {}
  }
}

final biometricAuthServiceProvider = Provider<BiometricAuthService>((ref) {
  return BiometricAuthService.instance;
});
