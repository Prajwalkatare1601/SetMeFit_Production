import 'package:flutter/foundation.dart';

enum MetricState { present, missing, invalid }

@immutable
class MetricReading<T> {
  final T? value;
  final MetricState state;
  final DateTime? recordedAt;
  final String? reason;

  const MetricReading({
    this.value,
    required this.state,
    this.recordedAt,
    this.reason,
  });

  const MetricReading.missing([String? reason])
      : value = null,
        state = MetricState.missing,
        recordedAt = null,
        reason = reason ?? 'Missing';

  const MetricReading.invalid(String reason, {this.recordedAt})
      : value = null,
        state = MetricState.invalid,
        reason = reason;

  const MetricReading.present(this.value, {this.recordedAt})
      : state = MetricState.present,
        reason = null;

  bool get isValid => state == MetricState.present && value != null;
  bool get isMissing => state == MetricState.missing;
  bool get isInvalid => state == MetricState.invalid;
}

@immutable
class ActivityInputs {
  final MetricReading<double> steps;
  final MetricReading<double> runMinutes;
  final MetricReading<double> jogMinutes;
  final MetricReading<double> walkMinutes;
  final MetricReading<double> gymMinutes;
  final MetricReading<double> sportsMinutes;
  final MetricReading<double> yogaMinutes;
  final DateTime? recordedAt;
  final bool hasRecord;

  const ActivityInputs({
    this.steps = const MetricReading.missing(),
    this.runMinutes = const MetricReading.missing(),
    this.jogMinutes = const MetricReading.missing(),
    this.walkMinutes = const MetricReading.missing(),
    this.gymMinutes = const MetricReading.missing(),
    this.sportsMinutes = const MetricReading.missing(),
    this.yogaMinutes = const MetricReading.missing(),
    this.recordedAt,
    this.hasRecord = false,
  });
}

@immutable
class WellbeingInputs {
  final MetricReading<double> sleepHours;
  final MetricReading<double> meditationMinutes;
  final MetricReading<double> musicMinutes;
  final MetricReading<String> happinessMood;
  final MetricReading<String> hobbyLevel;
  final DateTime? recordedAt;
  final bool hasRecord;

  const WellbeingInputs({
    this.sleepHours = const MetricReading.missing(),
    this.meditationMinutes = const MetricReading.missing(),
    this.musicMinutes = const MetricReading.missing(),
    this.happinessMood = const MetricReading.missing(),
    this.hobbyLevel = const MetricReading.missing(),
    this.recordedAt,
    this.hasRecord = false,
  });
}

@immutable
class DietInputs {
  final MetricReading<double> calories;
  final MetricReading<double> protein;
  final MetricReading<double> carbs;
  final MetricReading<double> fat;
  final MetricReading<String> onboardingFoodQuality;
  final DateTime? recordedAt;
  final bool hasRecord;

  const DietInputs({
    this.calories = const MetricReading.missing(),
    this.protein = const MetricReading.missing(),
    this.carbs = const MetricReading.missing(),
    this.fat = const MetricReading.missing(),
    this.onboardingFoodQuality = const MetricReading.missing(),
    this.recordedAt,
    this.hasRecord = false,
  });
}

@immutable
class MedicalVitalsInputs {
  final MetricReading<double> systolic;
  final MetricReading<double> diastolic;
  final MetricReading<double> hba1c;
  final MetricReading<double> sugar;
  final MetricReading<double> ldl;
  final MetricReading<double> hdl;
  final MetricReading<double> triglycerides;
  final MetricReading<double> hb;
  final MetricReading<double> thyroidTsh;
  final MetricReading<String> gastricSeverity;
  final MetricReading<double> pulse;
  final DateTime? recordedAt;
  final bool hasRecord;

  const MedicalVitalsInputs({
    this.systolic = const MetricReading.missing(),
    this.diastolic = const MetricReading.missing(),
    this.hba1c = const MetricReading.missing(),
    this.sugar = const MetricReading.missing(),
    this.ldl = const MetricReading.missing(),
    this.hdl = const MetricReading.missing(),
    this.triglycerides = const MetricReading.missing(),
    this.hb = const MetricReading.missing(),
    this.thyroidTsh = const MetricReading.missing(),
    this.gastricSeverity = const MetricReading.missing(),
    this.pulse = const MetricReading.missing(),
    this.recordedAt,
    this.hasRecord = false,
  });
}

@immutable
class TongueInputs {
  final MetricReading<String> color;
  final MetricReading<String> coating;
  final MetricReading<String> cracks;
  final MetricReading<String> moisture;
  final MetricReading<String> shape;
  final DateTime? recordedAt;
  final bool hasRecord;

  const TongueInputs({
    this.color = const MetricReading.missing(),
    this.coating = const MetricReading.missing(),
    this.cracks = const MetricReading.missing(),
    this.moisture = const MetricReading.missing(),
    this.shape = const MetricReading.missing(),
    this.recordedAt,
    this.hasRecord = false,
  });
}

@immutable
class NormalizedHealthData {
  final String? userId;
  final ActivityInputs activity;
  final WellbeingInputs wellbeing;
  final DietInputs diet;
  final MedicalVitalsInputs vitals;
  final TongueInputs tongue;
  final Map<String, dynamic> activityRaw;
  final Map<String, dynamic> wellbeingRaw;
  final Map<String, dynamic> dietRaw;
  final Map<String, dynamic> vitalsRaw;
  final Map<String, dynamic> tongueRaw;
  final Map<String, dynamic> targetsRaw;

  const NormalizedHealthData({
    this.userId,
    this.activity = const ActivityInputs(),
    this.wellbeing = const WellbeingInputs(),
    this.diet = const DietInputs(),
    this.vitals = const MedicalVitalsInputs(),
    this.tongue = const TongueInputs(),
    this.activityRaw = const {},
    this.wellbeingRaw = const {},
    this.dietRaw = const {},
    this.vitalsRaw = const {},
    this.tongueRaw = const {},
    this.targetsRaw = const {},
  });

  bool get hasAnyLogs =>
      activity.hasRecord ||
      wellbeing.hasRecord ||
      diet.hasRecord ||
      vitals.hasRecord ||
      tongue.hasRecord;

  Map<String, dynamic> toLegacyCombinedMap() => {
        'activity': activityRaw,
        'wellbeing': wellbeingRaw,
        'diet': dietRaw,
        'vitals': vitalsRaw,
        'tongue': tongueRaw,
        'targets': targetsRaw,
      };
}

@immutable
class CategoryScoreBreakdown {
  final String name;
  final double score;
  final double maxScore;
  final int totalMetrics;
  final int trackedMetrics;
  final List<String> missingMetrics;
  final List<String> invalidMetrics;
  final DateTime? latestTimestamp;

  const CategoryScoreBreakdown({
    required this.name,
    required this.score,
    required this.maxScore,
    required this.totalMetrics,
    required this.trackedMetrics,
    this.missingMetrics = const [],
    this.invalidMetrics = const [],
    this.latestTimestamp,
  });

  double get percentOfMax =>
      maxScore <= 0 ? 0.0 : (score / maxScore).clamp(0.0, 1.0);

  bool get hasData => trackedMetrics > 0;
}

@immutable
class HealthScoreBreakdown {
  static const double baselineScore = 250.0;
  static const double minTotalScore = 250.0;
  static const double maxTotalScore = 1000.0;

  final double? finalScore;
  final bool isUsingInitialProfileFallback;
  final CategoryScoreBreakdown activity;
  final CategoryScoreBreakdown wellbeing;
  final CategoryScoreBreakdown diet;
  final CategoryScoreBreakdown vitals;
  final CategoryScoreBreakdown tongue;
  final List<String> wellnessInsights;
  final List<String> wellnessSuggestions;

  const HealthScoreBreakdown({
    required this.finalScore,
    required this.isUsingInitialProfileFallback,
    required this.activity,
    required this.wellbeing,
    required this.diet,
    required this.vitals,
    required this.tongue,
    this.wellnessInsights = const [],
    this.wellnessSuggestions = const [],
  });

  List<CategoryScoreBreakdown> get categories => [
        activity,
        wellbeing,
        diet,
        vitals,
        tongue,
      ];

  Map<String, double> get pillarMap => {
        'Activity': activity.score,
        'Wellbeing': wellbeing.score,
        'Diet': diet.score,
        'Vitals': vitals.score,
        'Tongue': tongue.score,
      };

  int get totalMetricsCount =>
      categories.fold(0, (sum, cat) => sum + cat.totalMetrics);

  int get totalTrackedMetricsCount =>
      categories.fold(0, (sum, cat) => sum + cat.trackedMetrics);

  double get overallCoveragePercent => totalMetricsCount == 0
      ? 0.0
      : (totalTrackedMetricsCount / totalMetricsCount * 100.0).clamp(0.0, 100.0);

  int? get tongueScoreOutOf100 => tongue.hasData
      ? ((tongue.score / tongue.maxScore) * 100.0).round().clamp(0, 100)
      : null;

  List<String> get allMissingMetrics => [
        ...activity.missingMetrics.map((m) => 'Activity: $m'),
        ...wellbeing.missingMetrics.map((m) => 'Wellbeing: $m'),
        ...diet.missingMetrics.map((m) => 'Diet: $m'),
        ...vitals.missingMetrics.map((m) => 'Medical: $m'),
        ...tongue.missingMetrics.map((m) => 'Tongue: $m'),
      ];

  List<String> get allInvalidMetrics => [
        ...activity.invalidMetrics.map((m) => 'Activity: $m'),
        ...wellbeing.invalidMetrics.map((m) => 'Wellbeing: $m'),
        ...diet.invalidMetrics.map((m) => 'Diet: $m'),
        ...vitals.invalidMetrics.map((m) => 'Medical: $m'),
        ...tongue.invalidMetrics.map((m) => 'Tongue: $m'),
      ];
}

