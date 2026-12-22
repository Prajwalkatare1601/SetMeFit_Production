import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:setmefit/login/login_page.dart';
import 'package:setmefit/main.dart';
import 'package:setmefit/main_page.dart';
import 'package:setmefit/pages/user_profile.dart';
import 'package:setmefit/providers/auth_provider.dart';
import 'package:setmefit/providers/health_score_engine.dart';
import 'package:setmefit/providers/profile_provider.dart';
import 'package:setmefit/services/biometric_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);
}

class _FakeBiometricPrompt implements BiometricPromptAdapter {
  bool canCheck = true;
  bool deviceSupported = true;
  List<BiometricType> enrolled = [BiometricType.fingerprint];
  Future<bool> Function({
    required String localizedReason,
    required bool biometricOnly,
    required bool sensitiveTransaction,
    required bool persistAcrossBackgrounding,
  })? onAuthenticate;

  int authenticateCalls = 0;
  bool? lastBiometricOnly;

  @override
  Future<bool> canCheckBiometrics() async => canCheck;

  @override
  Future<bool> isDeviceSupported() async => deviceSupported;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required bool biometricOnly,
    required bool sensitiveTransaction,
    required bool persistAcrossBackgrounding,
  }) async {
    authenticateCalls++;
    lastBiometricOnly = biometricOnly;
    if (onAuthenticate != null) {
      return onAuthenticate!(
        localizedReason: localizedReason,
        biometricOnly: biometricOnly,
        sensitiveTransaction: sensitiveTransaction,
        persistAcrossBackgrounding: persistAcrossBackgrounding,
      );
    }
    return true;
  }
}

Session _makeSession(String userId, {bool expired = false}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
  final expSeconds = expired
      ? (DateTime.now().subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000)
      : (DateTime.now().add(const Duration(hours: 2)).millisecondsSinceEpoch ~/ 1000);
  final payload = base64Url
      .encode(utf8.encode('{"sub":"$userId","exp":$expSeconds,"role":"authenticated"}'))
      .replaceAll('=', '');
  return Session(
    accessToken: '$header.$payload.sig',
    tokenType: 'bearer',
    refreshToken: 'refresh-$userId',
    expiresIn: expired ? 0 : 7200,
    user: User(
      id: userId,
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00.000Z',
      email: '$userId@example.com',
    ),
  );
}

void main() {
  final fakeClient = SupabaseClient(
    'https://szjnitnglsxsneqvrrci.supabase.co',
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8',
  );

  group('BiometricAuthService scenarios', () {
    test('1 & 2. New user starts disabled; enabling requires fingerprint verification and stores preference securely', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );

      expect(await service.isEnabledForCurrentUser(), isFalse);
      expect(await service.shouldPromptBiometricUnlockOnLaunch(), isFalse);

      // Failed verification must NOT enable biometric auth.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => false;
      final failedEnable = await service.enableForCurrentUser();
      expect(failedEnable.isSuccess, isFalse);
      expect(await service.isEnabledForCurrentUser(), isFalse);
      expect(store.data.isEmpty, isTrue);

      // Successful verification enables biometric auth and binds user-a without storing passwords/templates.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => true;
      final successEnable = await service.enableForCurrentUser();
      expect(successEnable.isSuccess, isTrue);
      expect(prompt.lastBiometricOnly, isTrue);
      expect(await service.isEnabledForCurrentUser(), isTrue);
      expect(await service.shouldPromptBiometricUnlockOnLaunch(), isTrue);
      expect(store.data.values.any((v) => v.contains('password')), isFalse);
    });

    test('3, 4, 5, 11. Successful unlock, incorrect fingerprint, cancel, and app reopen restore', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');

      final firstRunService = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );
      expect((await firstRunService.enableForCurrentUser()).isSuccess, isTrue);

      // Simulate force-close & reopen with a new service instance backed by same secure storage + retained session.
      final reopenedService = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );
      expect(await reopenedService.shouldPromptBiometricUnlockOnLaunch(), isTrue);

      // Incorrect fingerprint
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => false;
      final failRes = await reopenedService.unlockExistingSession();
      expect(failRes.unlocked, isFalse);
      expect(failRes.status, BiometricAuthStatus.failed);

      // User cancels
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async {
        throw const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      };
      final cancelRes = await reopenedService.unlockExistingSession();
      expect(cancelRes.unlocked, isFalse);
      expect(cancelRes.status, BiometricAuthStatus.canceled);

      // Correct fingerprint
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => true;
      final okRes = await reopenedService.unlockExistingSession();
      expect(okRes.unlocked, isTrue);
      expect(okRes.status, BiometricAuthStatus.success);
    });

    test('6 & 7. Device without hardware or without registered fingerprints handled gracefully', () async {
      final store = _InMemorySecureStore();
      final noHwPrompt = _FakeBiometricPrompt()
        ..canCheck = false
        ..deviceSupported = false
        ..enrolled = [];

      final noHwService = BiometricAuthService(
        promptAdapter: noHwPrompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => _makeSession('user-a'),
      );
      expect(await noHwService.checkBiometricAvailability(), BiometricAvailability.noHardware);
      final noHwEnable = await noHwService.enableForCurrentUser();
      expect(noHwEnable.status, BiometricAuthStatus.notAvailable);

      final notEnrolledPrompt = _FakeBiometricPrompt()
        ..canCheck = true
        ..deviceSupported = true
        ..enrolled = [];
      final notEnrolledService = BiometricAuthService(
        promptAdapter: notEnrolledPrompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => _makeSession('user-a'),
      );
      expect(await notEnrolledService.checkBiometricAvailability(), BiometricAvailability.notEnrolled);
      final notEnrolledEnable = await notEnrolledService.enableForCurrentUser();
      expect(notEnrolledEnable.status, BiometricAuthStatus.notEnrolled);
    });

    test('8 & 9. Disabling biometric auth and logging out prevent fingerprint unlock of previous account', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );
      expect((await service.enableForCurrentUser()).isSuccess, isTrue);

      await service.disableForCurrentUser();
      expect(await service.isEnabledForCurrentUser(), isFalse);
      expect((await service.unlockExistingSession()).unlocked, isFalse);

      // Re-enable, then log out
      expect((await service.enableForCurrentUser()).isSuccess, isTrue);
      await service.onUserLogout();
      activeSession = null;

      final afterLogoutRes = await service.unlockExistingSession();
      expect(afterLogoutRes.unlocked, isFalse);
      expect(await service.getActiveBiometricUserId(), isNull);
    });

    test('10. Expired Supabase session attempts refresh and clears lock cleanly if refresh fails', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');
      var signOutCount = 0;

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
        sessionRefresher: () async => throw const AuthException('Refresh token expired'),
        signOutHandler: () async {
          signOutCount++;
          activeSession = null;
        },
      );

      expect((await service.enableForCurrentUser()).isSuccess, isTrue);

      // Now simulate token expiration
      activeSession = _makeSession('user-a', expired: true);
      final res = await service.unlockExistingSession();
      expect(res.unlocked, isFalse);
      expect(res.sessionExpired, isTrue);
      expect(signOutCount, 1);
      expect(await service.getActiveBiometricUserId(), isNull);
    });

    test('12. Multiple users on same device are strictly isolated', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );
      expect((await service.enableForCurrentUser()).isSuccess, isTrue);

      // User B logs in interactively
      activeSession = _makeSession('user-b');
      await service.onUserAuthenticated('user-b');
      expect(await service.isEnabledForCurrentUser(), isFalse);
      expect(await service.shouldPromptBiometricUnlockOnLaunch(), isFalse);
      expect((await service.unlockExistingSession()).unlocked, isFalse);
    });

    test('Lockout fallback to device credential succeeds when allowed', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
      );
      expect((await service.enableForCurrentUser()).isSuccess, isTrue);

      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async {
        if (biometricOnly) {
          throw const LocalAuthException(code: LocalAuthExceptionCode.biometricLockout);
        }
        return true;
      };

      final res = await service.unlockExistingSession(allowDeviceCredentialFallback: true);
      expect(res.unlocked, isTrue);
    });

    test('Startup routing separates Supabase session state from biometric toggle state', () async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession;
      var signOutCount = 0;

      BiometricAuthService makeService() => BiometricAuthService(
            promptAdapter: prompt,
            secureStore: store,
            supabaseClient: fakeClient,
            sessionReader: () => activeSession,
            sessionRefresher: () async => throw const AuthException('Expired'),
            signOutHandler: () async {
              signOutCount++;
              activeSession = null;
            },
          );

      // 1. No session -> unauthenticated
      expect(await makeService().resolveStartupState(), StartupDestination.unauthenticated);

      // 2. Logged in, fingerprint disabled -> direct to dashboard
      activeSession = _makeSession('user-a');
      expect(await makeService().resolveStartupState(), StartupDestination.dashboard);

      // 3. Enable fingerprint -> account stays logged in, startup requires biometric lock
      final s1 = makeService();
      expect((await s1.enableForCurrentUser()).isSuccess, isTrue);
      expect(activeSession, isNotNull);
      expect(signOutCount, 0);
      expect(await makeService().resolveStartupState(), StartupDestination.biometricLock);

      // 4. Disable fingerprint -> account stays logged in, startup goes directly to dashboard without biometric prompt
      await makeService().disableForCurrentUser();
      expect(activeSession, isNotNull);
      expect(signOutCount, 0);
      expect(await makeService().isEnabledForCurrentUser(), isFalse);
      expect(await makeService().resolveStartupState(), StartupDestination.dashboard);

      // 5. Expired session -> signs out cleanly and redirects to unauthenticated
      activeSession = _makeSession('user-a', expired: true);
      expect(await makeService().resolveStartupState(), StartupDestination.unauthenticated);
      expect(signOutCount, 1);
      expect(activeSession, isNull);
    });
  });

  group('UI integration tests', () {
    testWidgets('LoginPage displays fingerprint button with text and handles unauthenticated tap safely', (tester) async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => null,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseProvider.overrideWithValue(fakeClient),
            biometricAuthServiceProvider.overrideWithValue(service),
          ],
          child: const MaterialApp(
            home: LoginPage(preLoginData: {}),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
      expect(find.text('Login with Fingerprint'), findsOneWidget);

      await tester.ensureVisible(find.text('Login with Fingerprint'));
      await tester.tap(find.text('Login with Fingerprint'));
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('No active session found'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('LoginPage unlocks into MainPage when fingerprint verifies existing session', (tester) async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      final session = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => session,
      );
      await service.enableForCurrentUser();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseProvider.overrideWithValue(fakeClient),
            biometricAuthServiceProvider.overrideWithValue(service),
            authUserIdProvider.overrideWith((ref) => Stream.value('user-a')),
            userProfileProvider.overrideWith(
              (ref) => UserProfileNotifier(
                ref,
                client: fakeClient,
                fetchOverride: (_) async => {'id': 'user-a', 'nickname': 'Luna'},
              ),
            ),
            healthDataStreamProvider.overrideWith((ref) => Stream.value({})),
            initialHealthScoreProvider.overrideWith((ref) async => 650.0),
            userTargetsStreamProvider.overrideWith((ref) => Stream.value({})),
          ],
          child: const MaterialApp(
            home: LoginPage(preLoginData: {}),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      await tester.ensureVisible(find.text('Login with Fingerprint'));
      await tester.tap(find.text('Login with Fingerprint'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      // Verify navigation reached MainPage (contains Home/AI Plan/Calculator/Profile nav labels).
      expect(find.text('Profile'), findsOneWidget);
    });

    testWidgets('UserProfilePage shows Security & Privacy section and enables fingerprint only after verification', (tester) async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      final session = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => session,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricAuthServiceProvider.overrideWithValue(service),
            authUserIdProvider.overrideWith((ref) => Stream.value('user-a')),
            userProfileProvider.overrideWith(
              (ref) => UserProfileNotifier(
                ref,
                client: fakeClient,
                fetchOverride: (_) async => {
                  'id': 'user-a',
                  'first_name': 'Luna',
                  'last_name': 'Verma',
                  'nickname': 'Luna',
                },
              ),
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: UserProfilePage()),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -450));
      await tester.pump();

      expect(find.text('SECURITY & PRIVACY'), findsOneWidget);
      expect(find.text('Fingerprint Authentication'), findsOneWidget);
      expect(find.text('Available on this device'), findsOneWidget);

      final switchFinder = find.byType(Switch);
      expect(switchFinder, findsOneWidget);
      expect(tester.widget<Switch>(switchFinder).value, isFalse);

      // Cancelled verification keeps switch OFF.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async {
        throw const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      };
      await tester.ensureVisible(switchFinder);
      await tester.tap(switchFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<Switch>(switchFinder).value, isFalse);

      // Successful verification enables switch ON.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => true;
      await tester.tap(switchFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<Switch>(switchFinder).value, isTrue);
      await tester.pump(const Duration(seconds: 5));

      // Disabling keeps user on profile without triggering logout/redirect.
      await tester.tap(switchFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.widget<Switch>(switchFinder).value, isFalse);
      expect(session, isNotNull);
      expect(find.text('SECURITY & PRIVACY'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('PostSplashGate goes directly to Dashboard when session exists and fingerprint is disabled', (tester) async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      final session = _makeSession('user-a');

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => session,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            biometricAuthServiceProvider.overrideWithValue(service),
          ],
          child: MaterialApp(
            home: PostSplashGate(
              unauthenticatedBuilder: (_) => const Scaffold(body: Text('UNAUTH_PAGE')),
              dashboardBuilder: (_) => const Scaffold(body: Text('DASHBOARD_PAGE')),
              biometricLockBuilder: (_) => const Scaffold(body: Text('LOCK_PAGE')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('DASHBOARD_PAGE'), findsOneWidget);
      expect(find.text('UNAUTH_PAGE'), findsNothing);
      expect(find.text('LOCK_PAGE'), findsNothing);
      expect(prompt.authenticateCalls, 0);
    });

    testWidgets('MainPage(lockOnOpen: true) stays locked without destroying session when fingerprint canceled, then unlocks on retry', (tester) async {
      final store = _InMemorySecureStore();
      final prompt = _FakeBiometricPrompt();
      Session? activeSession = _makeSession('user-a');
      var signOutCount = 0;

      final service = BiometricAuthService(
        promptAdapter: prompt,
        secureStore: store,
        supabaseClient: fakeClient,
        sessionReader: () => activeSession,
        signOutHandler: () async {
          signOutCount++;
          activeSession = null;
        },
      );
      await service.enableForCurrentUser();

      // Next prompt on MainPage open gets canceled by user.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async {
        throw const LocalAuthException(code: LocalAuthExceptionCode.userCanceled);
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            supabaseProvider.overrideWithValue(fakeClient),
            biometricAuthServiceProvider.overrideWithValue(service),
            authUserIdProvider.overrideWith((ref) => Stream.value('user-a')),
            userProfileProvider.overrideWith(
              (ref) => UserProfileNotifier(
                ref,
                client: fakeClient,
                fetchOverride: (_) async => {'id': 'user-a', 'nickname': 'Luna'},
              ),
            ),
            healthDataStreamProvider.overrideWith((ref) => Stream.value({})),
            initialHealthScoreProvider.overrideWith((ref) async => 650.0),
            userTargetsStreamProvider.overrideWith((ref) => Stream.value({})),
          ],
          child: const MaterialApp(
            home: MainPage(lockOnOpen: true),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Still locked, session intact, NOT logged out.
      expect(find.text('SetMeFit Locked'), findsOneWidget);
      expect(find.text('Fingerprint authentication was canceled.'), findsOneWidget);
      expect(activeSession, isNotNull);
      expect(signOutCount, 0);

      // User retries with valid fingerprint -> unlocks directly into MainPage dashboard.
      prompt.onAuthenticate = ({required localizedReason, required biometricOnly, required sensitiveTransaction, required persistAcrossBackgrounding}) async => true;
      await tester.tap(find.text('Unlock with Fingerprint'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('SetMeFit Locked'), findsNothing);
      expect(activeSession, isNotNull);
      expect(signOutCount, 0);
    });
  });
}
