import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/services/health_field_mapper.dart';
import 'package:setmefit/services/health_scoring_service.dart';

void main() {
  group('HealthScoringService & HealthFieldMapper Stabilization', () {
    test('preserves baseline 250 and weights 150/112.5/150/225/112.5 = 1000', () {
      final optimal = HealthFieldMapper.fromRawTables(
        userId: 'user-1',
        activityRow: {'steps': 10000, 'gym_min': 60, 'date': '2026-12-03'},
        wellbeingRow: {
          'sleep_hours': 8.0,
          'meditation_min': 20,
          'happiness_mood': 'Delighted',
          'music_min': 20,
          'hobby_level': 'Expert',
          'log_date': '2026-12-03',
        },
        dietRows: [
          {
            'log_date': '2026-12-03',
            'total_calories': 2000,
            'total_protein': 50,
            'total_carbs': 250,
            'total_fat': 70,
          }
        ],
        medicalVitalsRows: [
          {
            'updated_at': '2026-12-03T10:00:00Z',
            'systolic': 118,
            'diastolic': 76,
            'hba1c': 5.3,
            'ldl': 85,
            'hdl': 55,
            'triglycerides': 110,
            'hb': 14.2,
            'thyroid_tsh': 2.0,
            'gastric_severity': false,
            'pulse': 70,
          }
        ],
        tongueRow: {
          'timestamp': '2026-12-03T10:00:00Z',
          'color': 'Normal Pink',
          'coating': 'Thin White',
          'cracks': 'None',
          'moisture': 'Normal',
          'shape': 'Normal',
        },
      );

      final result = HealthScoringService.evaluate(optimal);
      expect(result.activity.score, 150.0);
      expect(result.wellbeing.score, 112.5);
      expect(result.diet.score, 150.0);
      expect(result.vitals.score, 225.0);
      expect(result.tongue.score, 112.5);
      expect(result.finalScore, 1000.0);
    });

    test('identical input data always produces identical score', () {
      final raw = {
        'activity': {'steps': 6500, 'yoga_min': 30, 'date': '2026-12-01'},
        'wellbeing': {'sleep_hours': 7.5, 'meditation_min': 10, 'happiness_mood': 'Happy', 'log_date': '2026-12-01'},
        'diet': {'total_calories': 1700, 'total_protein': 40, 'total_carbs': 200, 'total_fat': 50, 'log_date': '2026-12-01'},
        'vitals': {'systolic': 125, 'diastolic': 82, 'sugar': 95, 'pulse': 72, 'updated_at': '2026-12-01T08:00:00Z'},
        'tongue': {'color': 'Pale', 'coating': 'Thick White', 'cracks': 'Mild', 'moisture': 'Moist', 'shape': 'Scalloped (Teeth Marks)', 'timestamp': '2026-12-01T08:00:00Z'},
      };

      final first = HealthScoringService.evaluateRawMap(raw, userId: 'u1');
      for (int i = 0; i < 15; i++) {
        final next = HealthScoringService.evaluateRawMap(raw, userId: 'u1');
        expect(next.finalScore, first.finalScore);
        expect(next.pillarMap, first.pillarMap);
      }
    });

    test('distinguishes missing (null) from explicit 0 and omits invalid medical inputs', () {
      final missingData = HealthFieldMapper.fromRawTables(
        userId: 'u1',
        wellbeingRow: {
          'log_date': '2026-12-03',
          'sleep_hours': null,
          'meditation_min': null,
          'music_min': null,
          'happiness_mood': 'NA',
        },
        medicalVitalsRow: {
          'updated_at': '2026-12-03T10:00:00Z',
          'systolic': 80,
          'diastolic': 120,
          'sugar': 0,
        },
      );
      final missingBreakdown = HealthScoringService.evaluate(missingData);
      expect(missingBreakdown.wellbeing.score, 0.0);
      expect(missingBreakdown.wellbeing.trackedMetrics, 0);
      expect(missingBreakdown.vitals.score, 0.0);
      expect(missingBreakdown.vitals.invalidMetrics, contains('Blood Pressure'));
      expect(missingBreakdown.vitals.invalidMetrics, contains('Glucose'));

      final explicitZero = HealthFieldMapper.fromRawTables(
        userId: 'u1',
        wellbeingRow: {'log_date': '2026-12-03', 'sleep_hours': 0, 'meditation_min': 0, 'music_min': 0},
      );
      final zeroBreakdown = HealthScoringService.evaluate(explicitZero);
      expect(zeroBreakdown.wellbeing.score, 0.0);
      expect(zeroBreakdown.wellbeing.trackedMetrics, 3);
    });

    test('merges older valid medical rows and ignores unbacked 0-kcal diet rows', () {
      final merged = HealthFieldMapper.mergeMedicalVitalsRows([
        {'updated_at': '2026-12-03T10:00:00Z', 'pulse': 72, 'hba1c': 5.4},
        {
          'updated_at': '2026-11-28T09:00:00Z',
          'systolic': 118,
          'diastolic': 78,
          'ldl': 90,
          'hdl': 50,
          'triglycerides': 120,
          'hb': 13.5,
          'thyroid_tsh': 1.8,
          'gastric_severity': false,
        },
      ]);

      final withZeroDiet = HealthFieldMapper.fromRawTables(
        userId: 'u1',
        dietRows: [
          {'log_date': '2026-12-03', 'total_calories': 0, 'total_protein': 0, 'total_carbs': 0, 'total_fat': 0},
        ],
        medicalVitalsRow: merged,
      );
      expect(withZeroDiet.diet.hasRecord, isFalse);
      final breakdown = HealthScoringService.evaluate(withZeroDiet);
      expect(breakdown.vitals.score, 225.0);
    });

    test('normalizes Tongue labels and onboarding responses without fake medical defaults', () {
      final tScore = HealthScoringService.scoreTongueMapOutOf100({
        'color': 'Normal Pink',
        'coating': 'Thin White',
        'cracks': 'None',
        'moisture': 'Normal',
        'shape': 'Scalloped (Teeth Marks)',
      });
      expect(tScore, 89);

      final onboarding = HealthFieldMapper.fromOnboardingResponses({
        'walking_steps': 0,
        'sleep_hours': 8,
        'systolic': null,
        'diastolic': null,
        'sugar_fasting': null,
        'hemoglobin': null,
        'heart_rate': null,
      });
      final breakdown = HealthScoringService.evaluate(onboarding);
      expect(breakdown.vitals.score, 0.0);
      expect(breakdown.wellbeing.score, 30.0);
      expect(breakdown.finalScore, 280.0);
    });
  });
}

