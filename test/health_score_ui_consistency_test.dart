import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/models/health_score_models.dart';
import 'package:setmefit/pages/healthscore_report.dart';
import 'package:setmefit/pages/home_page.dart';
import 'package:setmefit/pages/wheel.dart';
import 'package:setmefit/providers/health_score_engine.dart';
import 'package:setmefit/providers/profile_provider.dart';
import 'package:setmefit/services/health_field_mapper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _mockAuthUserProvider = StateProvider<String?>((ref) => 'user-a');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'test-anon-key',
    );
  });

  group('UI Consistency & Auth Switch Isolation', () {
    testWidgets('WheelWithCenter hides delta when 0 and shows "---" for 0 score', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WheelWithCenter(
              diameter: 280,
              labels: const ['Activities', 'Well-Being', 'Diet', 'Medical', 'Tongue'],
              icons: const [
                Icons.directions_run,
                Icons.self_improvement,
                Icons.restaurant,
                Icons.monitor_heart,
                Icons.spa,
              ],
              visibleScore: 0,
              delta: 0,
              minScore: 250,
              maxScore: 1000,
              onSliceTap: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      expect(find.text('---'), findsOneWidget);
      expect(find.text('+5'), findsNothing);
    });

    testWidgets('Dashboard, Wheel, Report, and finalScoreProvider agree and reset on account switch', (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final userAData = HealthFieldMapper.fromRawTables(
        userId: 'user-a',
        activityRow: {'steps': 10000, 'gym_min': 60, 'date': '2026-12-03'},
        wellbeingRow: {
          'sleep_hours': 8,
          'meditation_min': 20,
          'happiness_mood': 'Delighted',
          'music_min': 15,
          'hobby_level': 'Expert',
          'log_date': '2026-12-03',
        },
      );
      final userBData = HealthFieldMapper.fromRawTables(
        userId: 'user-b',
        activityRow: {'steps': 5000, 'date': '2026-12-03'},
      );

      final container = ProviderContainer(
        overrides: [
          authUserIdProvider.overrideWith((ref) => Stream.value(ref.watch(_mockAuthUserProvider))),
          initialHealthScoreProvider.overrideWith((ref) async => null),
          userProfileProvider.overrideWith(
            (ref) => UserProfileNotifier(
              ref,
              fetchOverride: (uid) async => {'id': uid, 'nickname': 'Tester'},
            ),
          ),
          normalizedHealthDataProvider.overrideWith((ref) {
            final uid = ref.watch(authUserIdProvider).valueOrNull;
            if (uid == 'user-a') return Stream.value(userAData);
            if (uid == 'user-b') return Stream.value(userBData);
            return Stream.value(const NormalizedHealthData());
          }),
        ],
      );
      addTearDown(container.dispose);

      // User A: 250 + 150 (Activity) + 112.5 (Wellbeing) = 512.5 -> displays 513
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: HomePage()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(seconds: 2));
      expect(container.read(finalScoreProvider).valueOrNull, 512.5);
      expect(find.text('513 Score'), findsOneWidget);
      expect(find.text('513'), findsOneWidget); // Wheel center
      expect(find.text('+5'), findsNothing);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: ScoreCalculator()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('513'), findsOneWidget);

      Future<void> pumpTicks() async {
        for (int i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      // Sign out clears cached score immediately
      container.read(_mockAuthUserProvider.notifier).state = null;
      await pumpTicks();
      expect(container.read(finalScoreProvider).valueOrNull, isNull);
      expect(find.text('---'), findsOneWidget);

      // Switching to User B loads strictly User B's score (250 + 30 = 280)
      container.read(_mockAuthUserProvider.notifier).state = 'user-b';
      await pumpTicks();
      expect(container.read(finalScoreProvider).valueOrNull, 280.0);
      expect(find.text('280'), findsOneWidget);
    });
  });
}
