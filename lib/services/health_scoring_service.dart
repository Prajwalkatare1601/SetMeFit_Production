import 'package:setmefit/models/health_score_models.dart';
import 'package:setmefit/services/health_field_mapper.dart';

/// Single authoritative health scoring engine preserving the existing baseline (250)
/// and category maximums: Activity (150), Wellbeing (112.5), Diet (150), Vitals (225), Tongue (112.5).
class HealthScoringService {
  const HealthScoringService._();

  static const double activityMax = 150.0;
  static const double wellbeingMax = 112.5;
  static const double dietMax = 150.0;
  static const double vitalsMax = 225.0;
  static const double tongueMax = 112.5;

  static HealthScoreBreakdown evaluate(
    NormalizedHealthData data, {
    double? initialProfileScore,
  }) {
    final activity = scoreActivity(data.activity);
    final wellbeing = scoreWellbeing(data.wellbeing);
    final diet = scoreDiet(data.diet);
    final vitals = scoreVitals(data.vitals);
    final tongue = scoreTongue(data.tongue);

    double? totalScore;
    bool usingFallback = false;

    if (data.hasAnyLogs) {
      totalScore = (HealthScoreBreakdown.baselineScore +
              activity.score +
              wellbeing.score +
              diet.score +
              vitals.score +
              tongue.score)
          .clamp(HealthScoreBreakdown.minTotalScore, HealthScoreBreakdown.maxTotalScore);
    } else if (initialProfileScore != null && !initialProfileScore.isNaN && initialProfileScore > 0) {
      totalScore = initialProfileScore.clamp(
        HealthScoreBreakdown.minTotalScore,
        HealthScoreBreakdown.maxTotalScore,
      );
      usingFallback = true;
    }

    return HealthScoreBreakdown(
      finalScore: totalScore,
      isUsingInitialProfileFallback: usingFallback,
      activity: activity,
      wellbeing: wellbeing,
      diet: diet,
      vitals: vitals,
      tongue: tongue,
      wellnessInsights: _buildWellnessInsights(data),
      wellnessSuggestions: _buildWellnessSuggestions(data),
    );
  }

  static HealthScoreBreakdown evaluateRawMap(
    Map<String, dynamic> data, {
    String? userId,
    double? initialProfileScore,
  }) {
    Map<String, dynamic>? asMap(dynamic v) =>
        v is Map<String, dynamic> ? v : (v is Map ? Map<String, dynamic>.from(v) : null);

    final normalized = HealthFieldMapper.fromRawTables(
      userId: userId,
      activityRow: asMap(data['activity']),
      wellbeingRow: asMap(data['wellbeing']),
      dietRow: asMap(data['diet']),
      medicalVitalsRow: asMap(data['vitals']),
      tongueRow: asMap(data['tongue']),
      targetsRow: asMap(data['targets']),
    );
    return evaluate(normalized, initialProfileScore: initialProfileScore);
  }

  static CategoryScoreBreakdown scoreActivity(ActivityInputs act) {
    double score = 0.0;
    final missing = <String>[];
    final invalid = <String>[];
    int tracked = 0;

    void track(String label, MetricReading<double> r) {
      if (r.isValid) {
        tracked++;
      } else if (r.isInvalid) {
        invalid.add(label);
      } else {
        missing.add(label);
      }
    }

    track('Steps', act.steps);
    track('Running', act.runMinutes);
    track('Jogging', act.jogMinutes);
    track('Walking', act.walkMinutes);
    track('Gym', act.gymMinutes);
    track('Sports', act.sportsMinutes);
    track('Yoga', act.yogaMinutes);

    if (act.steps.isValid) {
      score += (act.steps.value! / 10000.0 * 60.0).clamp(0.0, 60.0);
    }

    final exerciseWeight =
        ((act.runMinutes.isValid ? act.runMinutes.value! : 0.0) * 2.5) +
            ((act.jogMinutes.isValid ? act.jogMinutes.value! : 0.0) * 2.0) +
            ((act.gymMinutes.isValid ? act.gymMinutes.value! : 0.0) * 1.5) +
            ((act.sportsMinutes.isValid ? act.sportsMinutes.value! : 0.0) * 1.5) +
            ((act.yogaMinutes.isValid ? act.yogaMinutes.value! : 0.0) * 1.0) +
            ((act.walkMinutes.isValid ? act.walkMinutes.value! : 0.0) * 1.0);

    score += (exerciseWeight / 90.0 * 90.0).clamp(0.0, 90.0);

    return CategoryScoreBreakdown(
      name: 'Activity',
      score: score.clamp(0.0, activityMax),
      maxScore: activityMax,
      totalMetrics: 7,
      trackedMetrics: tracked,
      missingMetrics: missing,
      invalidMetrics: invalid,
      latestTimestamp: act.recordedAt,
    );
  }

  static CategoryScoreBreakdown scoreWellbeing(WellbeingInputs wb) {
    double score = 0.0;
    final missing = <String>[];
    final invalid = <String>[];
    int tracked = 0;

    if (wb.sleepHours.isValid) {
      tracked++;
      final sleep = wb.sleepHours.value!;
      if (sleep >= 7 && sleep <= 9) {
        score += 30.0;
      } else if (sleep > 9 || (sleep >= 6 && sleep < 7)) {
        score += 15.0;
      }
    } else if (wb.sleepHours.isInvalid) {
      invalid.add('Sleep');
    } else {
      missing.add('Sleep');
    }

    if (wb.meditationMinutes.isValid) {
      tracked++;
      score += (wb.meditationMinutes.value! / 20.0 * 25.0).clamp(0.0, 25.0);
    } else if (wb.meditationMinutes.isInvalid) {
      invalid.add('Meditation');
    } else {
      missing.add('Meditation');
    }

    if (wb.happinessMood.isValid) {
      tracked++;
      score += const {
        'delighted': 25.0,
        'happy': 20.0,
        'normal': 15.0,
        'sad': 5.0,
        'heartbroken': 0.0,
      }[wb.happinessMood.value] ?? 0.0;
    } else if (wb.happinessMood.isInvalid) {
      invalid.add('Mood');
    } else {
      missing.add('Mood');
    }

    // Missing or explicit 0 music minutes earn 0.0 (no free 5.0 baseline bug).
    if (wb.musicMinutes.isValid) {
      tracked++;
      final mins = wb.musicMinutes.value!;
      if (mins >= 15) {
        score += 12.5;
      } else if (mins > 0) {
        score += 5.0;
      }
    } else if (wb.musicMinutes.isInvalid) {
      invalid.add('Music');
    } else {
      missing.add('Music');
    }

    if (wb.hobbyLevel.isValid) {
      tracked++;
      score += const {
        'expert': 20.0,
        'talented': 15.0,
        'developing': 10.0,
        'exploring': 5.0,
      }[wb.hobbyLevel.value] ?? 0.0;
    } else if (wb.hobbyLevel.isInvalid) {
      invalid.add('Hobby');
    } else {
      missing.add('Hobby');
    }

    return CategoryScoreBreakdown(
      name: 'Wellbeing',
      score: score.clamp(0.0, wellbeingMax),
      maxScore: wellbeingMax,
      totalMetrics: 5,
      trackedMetrics: tracked,
      missingMetrics: missing,
      invalidMetrics: invalid,
      latestTimestamp: wb.recordedAt,
    );
  }

  static CategoryScoreBreakdown scoreDiet(DietInputs dt) {
    if (dt.onboardingFoodQuality.isValid &&
        !dt.calories.isValid &&
        !dt.protein.isValid &&
        !dt.carbs.isValid &&
        !dt.fat.isValid) {
      final qScore = const {
        'excellent': 150.0,
        'good': 100.0,
        'average': 60.0,
        'poor': 20.0,
      }[dt.onboardingFoodQuality.value] ?? 0.0;
      return CategoryScoreBreakdown(
        name: 'Diet',
        score: qScore.clamp(0.0, dietMax),
        maxScore: dietMax,
        totalMetrics: 1,
        trackedMetrics: 1,
        latestTimestamp: dt.recordedAt,
      );
    }

    double score = 0.0;
    final missing = <String>[];
    final invalid = <String>[];
    int tracked = 0;

    if (dt.calories.isValid) {
      tracked++;
      final totalCal = dt.calories.value!;
      if (totalCal > 0) {
        final calRatio = totalCal / 2000.0;
        if (calRatio <= 1.1 && calRatio >= 0.8) {
          score += 60.0;
        } else if (calRatio > 1.1) {
          score += (60.0 * (1.5 - calRatio)).clamp(0.0, 60.0);
        } else {
          score += (60.0 * calRatio).clamp(0.0, 60.0);
        }
      }
    } else if (dt.calories.isInvalid) {
      invalid.add('Calories');
    } else {
      missing.add('Calories');
    }

    void scoreMacro(String name, MetricReading<double> r, double target) {
      if (r.isValid) {
        tracked++;
        score += (r.value! / target * 30.0).clamp(0.0, 30.0);
      } else if (r.isInvalid) {
        invalid.add(name);
      } else {
        missing.add(name);
      }
    }

    scoreMacro('Protein', dt.protein, 50.0);
    scoreMacro('Carbs', dt.carbs, 250.0);
    scoreMacro('Fat', dt.fat, 70.0);

    return CategoryScoreBreakdown(
      name: 'Diet',
      score: score.clamp(0.0, dietMax),
      maxScore: dietMax,
      totalMetrics: 4,
      trackedMetrics: tracked,
      missingMetrics: missing,
      invalidMetrics: invalid,
      latestTimestamp: dt.recordedAt,
    );
  }

  static CategoryScoreBreakdown scoreVitals(MedicalVitalsInputs vt) {
    double score = 0.0;
    final missing = <String>[];
    final invalid = <String>[];
    int tracked = 0;

    if (vt.systolic.isValid && vt.diastolic.isValid) {
      tracked++;
      final sys = vt.systolic.value!;
      final dia = vt.diastolic.value!;
      if (sys <= 120 && dia <= 80) {
        score += 60.0;
      } else if (sys <= 130 && dia <= 85) {
        score += 40.0;
      } else if (sys <= 140 && dia <= 90) {
        score += 20.0;
      }
    } else if (vt.systolic.isInvalid || vt.diastolic.isInvalid) {
      invalid.add('Blood Pressure');
    } else {
      missing.add('Blood Pressure');
    }

    if (vt.hba1c.isValid) {
      tracked++;
      final hba1c = vt.hba1c.value!;
      if (hba1c < 5.7) {
        score += 60.0;
      } else if (hba1c < 6.5) {
        score += 30.0;
      }
    } else if (vt.sugar.isValid) {
      tracked++;
      final sugar = vt.sugar.value!;
      if (sugar < 100) {
        score += 50.0;
      } else if (sugar < 125) {
        score += 25.0;
      }
    } else if (vt.hba1c.isInvalid || vt.sugar.isInvalid) {
      invalid.add('Glucose');
    } else {
      missing.add('Glucose / HbA1c');
    }

    void scoreLipid(String name, MetricReading<double> r, bool Function(double) fn) {
      if (r.isValid) {
        tracked++;
        if (fn(r.value!)) score += 15.0;
      } else if (r.isInvalid) {
        invalid.add(name);
      } else {
        missing.add(name);
      }
    }

    scoreLipid('LDL', vt.ldl, (v) => v < 100);
    scoreLipid('HDL', vt.hdl, (v) => v > 40);
    scoreLipid('Triglycerides', vt.triglycerides, (v) => v < 150);

    if (vt.hb.isValid) {
      tracked++;
      if (vt.hb.value! >= 13.0) {
        score += 15.0;
      } else if (vt.hb.value! >= 11.0) {
        score += 7.0;
      }
    } else if (vt.hb.isInvalid) {
      invalid.add('Hemoglobin');
    } else {
      missing.add('Hemoglobin');
    }

    if (vt.thyroidTsh.isValid) {
      tracked++;
      final tsh = vt.thyroidTsh.value!;
      if (tsh >= 0.4 && tsh <= 4.0) score += 15.0;
    } else if (vt.thyroidTsh.isInvalid) {
      invalid.add('Thyroid TSH');
    } else {
      missing.add('Thyroid TSH');
    }

    if (vt.gastricSeverity.isValid) {
      tracked++;
      if (vt.gastricSeverity.value == 'none') {
        score += 15.0;
      } else if (vt.gastricSeverity.value == 'mild') {
        score += 7.0;
      }
    } else if (vt.gastricSeverity.isInvalid) {
      invalid.add('Gastric');
    } else {
      missing.add('Gastric');
    }

    if (vt.pulse.isValid) {
      tracked++;
      if (vt.pulse.value! >= 60 && vt.pulse.value! <= 100) score += 15.0;
    } else if (vt.pulse.isInvalid) {
      invalid.add('Pulse');
    } else {
      missing.add('Pulse');
    }

    return CategoryScoreBreakdown(
      name: 'Vitals',
      score: score.clamp(0.0, vitalsMax),
      maxScore: vitalsMax,
      totalMetrics: 9,
      trackedMetrics: tracked,
      missingMetrics: missing,
      invalidMetrics: invalid,
      latestTimestamp: vt.recordedAt,
    );
  }

  static CategoryScoreBreakdown scoreTongue(TongueInputs tg) {
    double score = 0.0;
    final missing = <String>[];
    final invalid = <String>[];
    int tracked = 0;

    void evalLookup(String label, MetricReading<String> reading, Map<String, double> points) {
      if (reading.isValid) {
        tracked++;
        score += points[reading.value] ?? 0.0;
      } else if (reading.isInvalid) {
        invalid.add(label);
      } else {
        missing.add(label);
      }
    }

    evalLookup('Color', tg.color, const {
      'pink': 25.0,
      'pale': 15.0,
      'red': 10.0,
      'deep red': 5.0,
      'purple': 2.0,
      'blue': 0.0,
    });
    evalLookup('Coating', tg.coating, const {
      'none': 25.0,
      'thin white': 25.0,
      'thick white': 15.0,
      'yellow': 10.0,
      'greasy': 5.0,
      'peeled': 0.0,
    });
    evalLookup('Cracks', tg.cracks, const {
      'none': 20.0,
      'mild': 15.0,
      'moderate': 10.0,
      'deep': 5.0,
      'horizontal': 5.0,
      'vertical': 5.0,
    });
    evalLookup('Moisture', tg.moisture, const {
      'normal': 20.0,
      'moist': 20.0,
      'slightly dry': 10.0,
      'dry': 5.0,
      'excessively wet': 5.0,
    });
    evalLookup('Shape', tg.shape, const {
      'normal': 22.5,
      'thin': 15.0,
      'swollen': 10.0,
      'scalloped': 10.0,
      'stiff': 5.0,
      'flabby': 5.0,
    });

    return CategoryScoreBreakdown(
      name: 'Tongue',
      score: score.clamp(0.0, tongueMax),
      maxScore: tongueMax,
      totalMetrics: 5,
      trackedMetrics: tracked,
      missingMetrics: missing,
      invalidMetrics: invalid,
      latestTimestamp: tg.recordedAt,
    );
  }

  static int scoreTongueMapOutOf100(Map<String, dynamic> raw) {
    final cat = scoreTongue(HealthFieldMapper.mapTongueRow(raw));
    if (!cat.hasData) return 0;
    return ((cat.score / tongueMax) * 100.0).round().clamp(0, 100);
  }

  static List<String> _buildWellnessInsights(NormalizedHealthData data) {
    final f = <String>[];
    final vt = data.vitals;
    if (vt.systolic.isValid && vt.diastolic.isValid && (vt.systolic.value! > 140 || vt.diastolic.value! > 90)) {
      f.add('Blood Pressure (${vt.systolic.value!.round()}/${vt.diastolic.value!.round()} mmHg): Above optimal target (<= 120/80).');
    }
    if (vt.hba1c.isValid && vt.hba1c.value! >= 6.5) {
      f.add('HbA1c (${vt.hba1c.value!}%): Above optimal wellness target (< 5.7%).');
    } else if (vt.sugar.isValid && vt.sugar.value! >= 100) {
      f.add('Blood Sugar (${vt.sugar.value!.round()} mg/dL): Above optimal fasting target (< 100 mg/dL).');
    }
    if ((vt.ldl.isValid && vt.ldl.value! >= 100) || (vt.triglycerides.isValid && vt.triglycerides.value! >= 150)) {
      f.add('Lipids: LDL or triglycerides sit above optimal wellness range.');
    }
    if (vt.hb.isValid && vt.hb.value! < 11.0) {
      f.add('Hemoglobin (${vt.hb.value!} g/dL): Below typical target (>= 13.0 g/dL).');
    }
    if (vt.gastricSeverity.isValid && vt.gastricSeverity.value == 'active') {
      f.add('Digestion: Active gastric discomfort noted.');
    }
    if (data.activity.steps.isValid && data.activity.steps.value! < 5000) {
      f.add('Activity: Daily steps (${data.activity.steps.value!.round()}) are below 5,000.');
    }
    if (data.wellbeing.sleepHours.isValid && data.wellbeing.sleepHours.value! < 6) {
      f.add('Sleep: Logged ${data.wellbeing.sleepHours.value} hrs (below 7-9 hr target).');
    }
    if (data.wellbeing.happinessMood.isValid && ['sad', 'heartbroken'].contains(data.wellbeing.happinessMood.value)) {
      f.add('Mood: Low mood indicator logged.');
    }
    if (f.isEmpty) {
      f.add(data.hasAnyLogs ? 'Logged indicators are within favorable ranges.' : 'No daily health logs recorded yet.');
    }
    return f;
  }

  static List<String> _buildWellnessSuggestions(NormalizedHealthData data) {
    final p = <String>[];
    final vt = data.vitals;
    if (vt.systolic.isValid && vt.systolic.value! > 130) {
      p.add('Blood Pressure: Track readings consistently and favor lower-sodium meals.');
    }
    if ((vt.hba1c.isValid && vt.hba1c.value! >= 5.7) || (vt.sugar.isValid && vt.sugar.value! >= 100)) {
      p.add('Glucose Balance: Emphasize high-fiber whole foods and limit refined sugars.');
    }
    if (vt.gastricSeverity.isValid && vt.gastricSeverity.value == 'active') {
      p.add('Gut Comfort: Leave a 3-hour gap between dinner and sleep.');
    }
    if (!data.activity.steps.isValid || data.activity.steps.value! < 10000) {
      p.add('Movement: Build toward 10,000 daily steps or structured exercise.');
    }
    if (!data.wellbeing.sleepHours.isValid || data.wellbeing.sleepHours.value! < 7) {
      p.add('Sleep Routine: Target 7-9 hours of consistent sleep.');
    }
    if (!data.wellbeing.meditationMinutes.isValid || data.wellbeing.meditationMinutes.value! < 10) {
      p.add('Mindfulness: Add 10-20 minutes of calm breathing or meditation.');
    }
    if (p.isEmpty) {
      p.add('Maintain your consistent daily tracking across all five categories.');
    }
    return p;
  }
}

