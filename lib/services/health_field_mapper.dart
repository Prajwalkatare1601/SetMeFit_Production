import 'package:setmefit/models/health_score_models.dart';

/// Normalizes Supabase table rows, UI display labels, and onboarding responses
/// into canonical [NormalizedHealthData] without coercing null/blank into 0.
class HealthFieldMapper {
  const HealthFieldMapper._();

  static const Set<String> _placeholderStrings = {
    '',
    '--',
    '--/--',
    'na',
    'n/a',
    'null',
    'none_logged',
    'not checked',
  };

  static double? parseNullableDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final d = raw.toDouble();
      return d.isNaN || d.isInfinite ? null : d;
    }
    final s = raw.toString().trim();
    if (_placeholderStrings.contains(s.toLowerCase())) return null;
    final parsed = double.tryParse(s);
    if (parsed == null || parsed.isNaN || parsed.isInfinite) return null;
    return parsed;
  }

  static String? parseNullableString(dynamic raw) {
    if (raw == null) return null;
    final s = raw.toString().trim();
    if (_placeholderStrings.contains(s.toLowerCase())) return null;
    return s;
  }

  static DateTime? parseTimestamp(Map<String, dynamic>? row, List<String> keys) {
    if (row == null) return null;
    for (final key in keys) {
      final raw = row[key];
      if (raw == null) continue;
      if (raw is DateTime) return raw;
      final parsed = DateTime.tryParse(raw.toString().trim());
      if (parsed != null) return parsed;
    }
    return null;
  }

  static MetricReading<double> parseDurationMinutes(
    dynamic raw, {
    DateTime? recordedAt,
    double maxMinutes = 1440.0,
  }) {
    if (raw == null) return const MetricReading.missing();
    dynamic target = raw;
    if (raw is Map) {
      target = raw['time'] ?? raw['minutes'] ?? raw['duration'];
      if (target == null) return const MetricReading.missing();
    }
    final str = target.toString().trim();
    if (_placeholderStrings.contains(str.toLowerCase())) {
      return const MetricReading.missing();
    }
    double? minutes;
    if (str.contains(':')) {
      final parts = str.split(':');
      if (parts.length == 2) {
        final mins = int.tryParse(parts[0].trim());
        final secs = int.tryParse(parts[1].trim());
        if (mins != null && secs != null && mins >= 0 && secs >= 0 && secs < 60) {
          minutes = mins + (secs / 60.0);
        }
      }
    } else {
      minutes = double.tryParse(str);
    }
    if (minutes == null || minutes.isNaN || minutes.isInfinite) {
      return MetricReading.invalid('Invalid duration "$str"', recordedAt: recordedAt);
    }
    if (minutes < 0 || minutes > maxMinutes) {
      return MetricReading.invalid('Out of range ($minutes)', recordedAt: recordedAt);
    }
    return MetricReading.present(minutes, recordedAt: recordedAt);
  }

  static MetricReading<double> _validateDoubleReading(
    dynamic raw, {
    required double min,
    required double max,
    bool allowZero = false,
    DateTime? recordedAt,
    required String label,
  }) {
    if (raw == null) return const MetricReading.missing();
    final str = raw.toString().trim();
    if (_placeholderStrings.contains(str.toLowerCase())) {
      return const MetricReading.missing();
    }
    final val = parseNullableDouble(raw);
    if (val == null) {
      return MetricReading.invalid('$label not numeric', recordedAt: recordedAt);
    }
    if (val == 0 && !allowZero) {
      return MetricReading.invalid('$label cannot be 0', recordedAt: recordedAt);
    }
    if (val < min || val > max) {
      return MetricReading.invalid('$label out of range ($val)', recordedAt: recordedAt);
    }
    return MetricReading.present(val, recordedAt: recordedAt);
  }

  static ActivityInputs mapActivityRow(Map<String, dynamic>? row) {
    if (row == null || row.isEmpty) return const ActivityInputs();
    final recordedAt = parseTimestamp(row, ['updated_at', 'date', 'created_at']);
    return ActivityInputs(
      steps: _validateDoubleReading(row['steps'], min: 0, max: 200000, allowZero: true, recordedAt: recordedAt, label: 'Steps'),
      runMinutes: parseDurationMinutes(row['run_data'] ?? row['running_mins'] ?? row['run_min'], recordedAt: recordedAt),
      jogMinutes: parseDurationMinutes(row['jog_data'] ?? row['jogging_mins'] ?? row['jog_min'], recordedAt: recordedAt),
      walkMinutes: parseDurationMinutes(row['walk_data'] ?? row['walk_min'], recordedAt: recordedAt),
      gymMinutes: _validateDoubleReading(row['gym_min'] ?? row['gym_mins'], min: 0, max: 1440, allowZero: true, recordedAt: recordedAt, label: 'Gym'),
      sportsMinutes: _validateDoubleReading(row['sports_min'] ?? row['total_sports_mins'], min: 0, max: 1440, allowZero: true, recordedAt: recordedAt, label: 'Sports'),
      yogaMinutes: _validateDoubleReading(row['yoga_min'] ?? row['yoga_mins'], min: 0, max: 1440, allowZero: true, recordedAt: recordedAt, label: 'Yoga'),
      recordedAt: recordedAt,
      hasRecord: true,
    );
  }

  static MetricReading<String> normalizeMood(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'delighted':
      case 'very positive':
        return MetricReading.present('delighted', recordedAt: recordedAt);
      case 'happy':
      case 'good':
        return MetricReading.present('happy', recordedAt: recordedAt);
      case 'normal':
      case 'neutral':
        return MetricReading.present('normal', recordedAt: recordedAt);
      case 'sad':
      case 'low':
        return MetricReading.present('sad', recordedAt: recordedAt);
      case 'heartbroken':
        return MetricReading.present('heartbroken', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown mood "$s"', recordedAt: recordedAt);
    }
  }

  static MetricReading<String> normalizeHobbyLevel(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'expert':
      case 'very often':
      case 'daily':
        return MetricReading.present('expert', recordedAt: recordedAt);
      case 'talented':
      case 'often':
        return MetricReading.present('talented', recordedAt: recordedAt);
      case 'developing':
      case 'sometimes':
        return MetricReading.present('developing', recordedAt: recordedAt);
      case 'exploring':
      case 'rarely':
        return MetricReading.present('exploring', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown hobby "$s"', recordedAt: recordedAt);
    }
  }

  static WellbeingInputs mapWellbeingRow(Map<String, dynamic>? row) {
    if (row == null || row.isEmpty) return const WellbeingInputs();
    final recordedAt = parseTimestamp(row, ['updated_at', 'log_date', 'created_at']);
    return WellbeingInputs(
      sleepHours: _validateDoubleReading(row['sleep_hours'], min: 0, max: 24, allowZero: true, recordedAt: recordedAt, label: 'Sleep'),
      meditationMinutes: _validateDoubleReading(row['meditation_min'], min: 0, max: 1440, allowZero: true, recordedAt: recordedAt, label: 'Meditation'),
      musicMinutes: _validateDoubleReading(row['music_min'], min: 0, max: 1440, allowZero: true, recordedAt: recordedAt, label: 'Music'),
      happinessMood: normalizeMood(row['happiness_mood'] ?? row['happiness'] ?? row['mood_level'], recordedAt: recordedAt),
      hobbyLevel: normalizeHobbyLevel(row['hobby_level'] ?? row['hobby'] ?? row['hobby_frequency'], recordedAt: recordedAt),
      recordedAt: recordedAt,
      hasRecord: true,
    );
  }

  static bool isUnbackedZeroDietRow(Map<String, dynamic> row) {
    if (row.isEmpty) return true;
    final cal = parseNullableDouble(row['total_calories'] ?? row['calories']);
    final prot = parseNullableDouble(row['total_protein']);
    final carb = parseNullableDouble(row['total_carbs']);
    final fat = parseNullableDouble(row['total_fat']);
    return (cal ?? 0) == 0 && (prot ?? 0) == 0 && (carb ?? 0) == 0 && (fat ?? 0) == 0;
  }

  static Map<String, dynamic> selectActiveDietRow(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return const {};
    final sorted = List<Map<String, dynamic>>.from(rows)
      ..sort((a, b) {
        final tsB = parseTimestamp(b, ['log_date', 'updated_at', 'created_at']);
        final tsA = parseTimestamp(a, ['log_date', 'updated_at', 'created_at']);
        if (tsA == null && tsB == null) return 0;
        if (tsA == null) return 1;
        if (tsB == null) return -1;
        return tsB.compareTo(tsA);
      });
    for (final row in sorted) {
      if (!isUnbackedZeroDietRow(row)) return row;
    }
    return const {};
  }

  static DietInputs mapDietRow(Map<String, dynamic>? row) {
    if (row == null || row.isEmpty || isUnbackedZeroDietRow(row)) {
      return const DietInputs();
    }
    final recordedAt = parseTimestamp(row, ['updated_at', 'log_date', 'created_at']);
    return DietInputs(
      calories: _validateDoubleReading(row['total_calories'] ?? row['calories'], min: 0, max: 20000, allowZero: true, recordedAt: recordedAt, label: 'Calories'),
      protein: _validateDoubleReading(row['total_protein'], min: 0, max: 1000, allowZero: true, recordedAt: recordedAt, label: 'Protein'),
      carbs: _validateDoubleReading(row['total_carbs'], min: 0, max: 2500, allowZero: true, recordedAt: recordedAt, label: 'Carbs'),
      fat: _validateDoubleReading(row['total_fat'], min: 0, max: 1000, allowZero: true, recordedAt: recordedAt, label: 'Fat'),
      recordedAt: recordedAt,
      hasRecord: true,
    );
  }

  static MetricReading<String> normalizeGastricSeverity(dynamic raw, {DateTime? recordedAt}) {
    if (raw == null) return const MetricReading.missing();
    if (raw is bool) {
      return MetricReading.present(raw ? 'active' : 'none', recordedAt: recordedAt);
    }
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'false':
      case 'none':
      case 'stable':
      case 'normal':
      case 'no':
        return MetricReading.present('none', recordedAt: recordedAt);
      case 'mild':
        return MetricReading.present('mild', recordedAt: recordedAt);
      case 'true':
      case 'active':
      case 'yes':
      case 'moderate':
      case 'severe':
        return MetricReading.present('active', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown gastric "$s"', recordedAt: recordedAt);
    }
  }

  /// Merges multiple `medical_vitals` rows newest-first per field so single-vital updates
  /// never wipe out older valid measurements.
  static Map<String, dynamic> mergeMedicalVitalsRows(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) return const {};
    final sorted = List<Map<String, dynamic>>.from(rows)
      ..sort((a, b) {
        final tsB = parseTimestamp(b, ['updated_at', 'log_date', 'created_at']);
        final tsA = parseTimestamp(a, ['updated_at', 'log_date', 'created_at']);
        if (tsA == null && tsB == null) return 0;
        if (tsA == null) return 1;
        if (tsB == null) return -1;
        return tsB.compareTo(tsA);
      });

    final Map<String, dynamic> merged = {};
    DateTime? latestUpdated;

    for (final row in sorted) {
      final ts = parseTimestamp(row, ['updated_at', 'log_date', 'created_at']);
      if (ts != null && (latestUpdated == null || ts.isAfter(latestUpdated))) {
        latestUpdated = ts;
      }

      if (!merged.containsKey('systolic') && !merged.containsKey('diastolic')) {
        final sys = parseNullableDouble(row['systolic']);
        final dia = parseNullableDouble(row['diastolic']);
        if (sys != null && dia != null && sys > 0 && dia > 0) {
          merged['systolic'] = row['systolic'];
          merged['diastolic'] = row['diastolic'];
        }
      }

      void pickNumeric(String canonicalKey, List<String> aliases) {
        if (merged.containsKey(canonicalKey)) return;
        for (final key in aliases) {
          if (row[key] == null) continue;
          final numVal = parseNullableDouble(row[key]);
          if (numVal != null && numVal > 0) {
            merged[canonicalKey] = row[key];
            return;
          }
        }
      }

      pickNumeric('hba1c', ['hba1c']);
      pickNumeric('sugar', ['sugar', 'sugar_level_fasting', 'sugar_fasting']);
      pickNumeric('ldl', ['ldl']);
      pickNumeric('hdl', ['hdl']);
      pickNumeric('triglycerides', ['triglycerides']);
      pickNumeric('hb', ['hb', 'hemoglobin']);
      pickNumeric('thyroid_tsh', ['thyroid_tsh', 'tsh']);
      pickNumeric('pulse', ['pulse', 'heart_rate']);

      if (!merged.containsKey('gastric_severity')) {
        final rawGastric = row['gastric_severity'] ?? row['gastric'] ?? row['gastric_status'];
        if (rawGastric != null && !normalizeGastricSeverity(rawGastric).isMissing) {
          merged['gastric_severity'] = rawGastric;
        }
      }
    }

    if (latestUpdated != null) {
      merged['updated_at'] = latestUpdated.toIso8601String();
    }
    return merged;
  }

  static MedicalVitalsInputs mapMedicalVitals(Map<String, dynamic>? row) {
    if (row == null || row.isEmpty) return const MedicalVitalsInputs();
    final recordedAt = parseTimestamp(row, ['updated_at', 'log_date', 'created_at']);

    var sysReading = _validateDoubleReading(row['systolic'], min: 40, max: 300, allowZero: false, recordedAt: recordedAt, label: 'Systolic');
    var diaReading = _validateDoubleReading(row['diastolic'], min: 20, max: 200, allowZero: false, recordedAt: recordedAt, label: 'Diastolic');
    if (sysReading.isValid && diaReading.isValid && sysReading.value! <= diaReading.value!) {
      sysReading = MetricReading.invalid('Systolic <= Diastolic', recordedAt: recordedAt);
      diaReading = MetricReading.invalid('Diastolic >= Systolic', recordedAt: recordedAt);
    } else if (sysReading.isValid != diaReading.isValid && (sysReading.isValid || diaReading.isValid)) {
      if (sysReading.isValid) sysReading = MetricReading.invalid('Incomplete BP', recordedAt: recordedAt);
      if (diaReading.isValid) diaReading = MetricReading.invalid('Incomplete BP', recordedAt: recordedAt);
    }

    return MedicalVitalsInputs(
      systolic: sysReading,
      diastolic: diaReading,
      hba1c: _validateDoubleReading(row['hba1c'], min: 2.0, max: 25.0, allowZero: false, recordedAt: recordedAt, label: 'HbA1c'),
      sugar: _validateDoubleReading(row['sugar'] ?? row['sugar_level_fasting'] ?? row['sugar_fasting'], min: 20, max: 1000, allowZero: false, recordedAt: recordedAt, label: 'Sugar'),
      ldl: _validateDoubleReading(row['ldl'], min: 5, max: 600, allowZero: false, recordedAt: recordedAt, label: 'LDL'),
      hdl: _validateDoubleReading(row['hdl'], min: 5, max: 200, allowZero: false, recordedAt: recordedAt, label: 'HDL'),
      triglycerides: _validateDoubleReading(row['triglycerides'], min: 10, max: 5000, allowZero: false, recordedAt: recordedAt, label: 'Triglycerides'),
      hb: _validateDoubleReading(row['hb'] ?? row['hemoglobin'], min: 2.0, max: 25.0, allowZero: false, recordedAt: recordedAt, label: 'Hemoglobin'),
      thyroidTsh: _validateDoubleReading(row['thyroid_tsh'] ?? row['tsh'], min: 0.01, max: 200.0, allowZero: false, recordedAt: recordedAt, label: 'TSH'),
      gastricSeverity: normalizeGastricSeverity(row['gastric_severity'] ?? row['gastric'] ?? row['gastric_status'], recordedAt: recordedAt),
      pulse: _validateDoubleReading(row['pulse'] ?? row['heart_rate'], min: 25, max: 250, allowZero: false, recordedAt: recordedAt, label: 'Pulse'),
      recordedAt: recordedAt,
      hasRecord: row.isNotEmpty,
    );
  }

  static MetricReading<String> normalizeTongueColor(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'pink':
      case 'normal pink':
        return MetricReading.present('pink', recordedAt: recordedAt);
      case 'pale':
      case 'light pink':
      case 'whitish':
        return MetricReading.present('pale', recordedAt: recordedAt);
      case 'red':
      case 'yellowish':
        return MetricReading.present('red', recordedAt: recordedAt);
      case 'deep red':
        return MetricReading.present('deep red', recordedAt: recordedAt);
      case 'purple':
        return MetricReading.present('purple', recordedAt: recordedAt);
      case 'blue':
        return MetricReading.present('blue', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown tongue color "$s"', recordedAt: recordedAt);
    }
  }

  static MetricReading<String> normalizeTongueCoating(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'none':
      case 'thin white':
      case 'thick white':
      case 'yellow':
      case 'greasy':
      case 'peeled':
        return MetricReading.present(s.toLowerCase(), recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown tongue coating "$s"', recordedAt: recordedAt);
    }
  }

  static MetricReading<String> normalizeTongueCracks(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'none':
        return MetricReading.present('none', recordedAt: recordedAt);
      case 'mild':
      case 'small':
        return MetricReading.present('mild', recordedAt: recordedAt);
      case 'moderate':
      case 'deep':
      case 'horizontal':
      case 'vertical':
        return MetricReading.present(s.toLowerCase(), recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown tongue cracks "$s"', recordedAt: recordedAt);
    }
  }

  static MetricReading<String> normalizeTongueMoisture(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'normal':
      case 'no':
        return MetricReading.present('normal', recordedAt: recordedAt);
      case 'moist':
        return MetricReading.present('moist', recordedAt: recordedAt);
      case 'slightly dry':
      case 'sometimes':
        return MetricReading.present('slightly dry', recordedAt: recordedAt);
      case 'dry':
      case 'often':
        return MetricReading.present('dry', recordedAt: recordedAt);
      case 'excessively wet':
        return MetricReading.present('excessively wet', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown tongue moisture "$s"', recordedAt: recordedAt);
    }
  }

  static MetricReading<String> normalizeTongueShape(dynamic raw, {DateTime? recordedAt}) {
    final s = parseNullableString(raw);
    if (s == null) return const MetricReading.missing();
    switch (s.toLowerCase()) {
      case 'normal':
      case 'thin':
      case 'stiff':
      case 'flabby':
        return MetricReading.present(s.toLowerCase(), recordedAt: recordedAt);
      case 'swollen':
      case 'slightly swollen':
        return MetricReading.present('swollen', recordedAt: recordedAt);
      case 'scalloped':
      case 'scalloped (teeth marks)':
        return MetricReading.present('scalloped', recordedAt: recordedAt);
      default:
        return MetricReading.invalid('Unknown tongue shape "$s"', recordedAt: recordedAt);
    }
  }

  static TongueInputs mapTongueRow(Map<String, dynamic>? row) {
    if (row == null || row.isEmpty) return const TongueInputs();
    final recordedAt = parseTimestamp(row, ['timestamp', 'updated_at', 'created_at']);
    return TongueInputs(
      color: normalizeTongueColor(row['color'] ?? row['tongue_color'], recordedAt: recordedAt),
      coating: normalizeTongueCoating(row['coating'] ?? row['tongue_coating'], recordedAt: recordedAt),
      cracks: normalizeTongueCracks(row['cracks'] ?? row['tongue_cracks'], recordedAt: recordedAt),
      moisture: normalizeTongueMoisture(row['moisture'] ?? row['moisture_level'] ?? row['tongue_moisture'], recordedAt: recordedAt),
      shape: normalizeTongueShape(row['shape'] ?? row['tongue_shape'], recordedAt: recordedAt),
      recordedAt: recordedAt,
      hasRecord: true,
    );
  }

  static NormalizedHealthData fromRawTables({
    String? userId,
    Map<String, dynamic>? activityRow,
    Map<String, dynamic>? wellbeingRow,
    List<Map<String, dynamic>>? dietRows,
    Map<String, dynamic>? dietRow,
    List<Map<String, dynamic>>? medicalVitalsRows,
    Map<String, dynamic>? medicalVitalsRow,
    Map<String, dynamic>? tongueRow,
    Map<String, dynamic>? targetsRow,
  }) {
    final activeDiet = dietRows != null
        ? selectActiveDietRow(dietRows)
        : (dietRow != null && !isUnbackedZeroDietRow(dietRow) ? dietRow : const <String, dynamic>{});
    final mergedVitals = medicalVitalsRows != null
        ? mergeMedicalVitalsRows(medicalVitalsRows)
        : (medicalVitalsRow ?? const <String, dynamic>{});

    final actMap = activityRow ?? const <String, dynamic>{};
    final wbMap = wellbeingRow ?? const <String, dynamic>{};
    final tgMap = tongueRow ?? const <String, dynamic>{};

    return NormalizedHealthData(
      userId: userId,
      activity: mapActivityRow(actMap),
      wellbeing: mapWellbeingRow(wbMap),
      diet: mapDietRow(activeDiet),
      vitals: mapMedicalVitals(mergedVitals),
      tongue: mapTongueRow(tgMap),
      activityRaw: actMap,
      wellbeingRaw: wbMap,
      dietRaw: activeDiet,
      vitalsRaw: mergedVitals,
      tongueRaw: tgMap,
      targetsRaw: targetsRow ?? const <String, dynamic>{},
    );
  }

  /// Maps onboarding answers strictly without injecting fake defaults for missing medical fields.
  static NormalizedHealthData fromOnboardingResponses(Map<String, dynamic> r) {
    final now = DateTime.now();
    final foodQuality = parseNullableString(r['food_quality']);

    var sysReading = _validateDoubleReading(r['systolic'], min: 40, max: 300, allowZero: false, recordedAt: now, label: 'Systolic');
    var diaReading = _validateDoubleReading(r['diastolic'], min: 20, max: 200, allowZero: false, recordedAt: now, label: 'Diastolic');
    if (sysReading.isValid && diaReading.isValid && sysReading.value! <= diaReading.value!) {
      sysReading = MetricReading.invalid('Systolic <= Diastolic', recordedAt: now);
      diaReading = MetricReading.invalid('Diastolic >= Systolic', recordedAt: now);
    } else if (sysReading.isValid != diaReading.isValid && (sysReading.isValid || diaReading.isValid)) {
      if (sysReading.isValid) sysReading = MetricReading.invalid('Incomplete BP', recordedAt: now);
      if (diaReading.isValid) diaReading = MetricReading.invalid('Incomplete BP', recordedAt: now);
    }

    return NormalizedHealthData(
      activity: ActivityInputs(
        steps: _validateDoubleReading(r['walking_steps'], min: 0, max: 200000, allowZero: true, recordedAt: now, label: 'Steps'),
        runMinutes: _validateDoubleReading(r['running_mins'], min: 0, max: 1440, allowZero: true, recordedAt: now, label: 'Running'),
        jogMinutes: _validateDoubleReading(r['jogging_mins'], min: 0, max: 1440, allowZero: true, recordedAt: now, label: 'Jogging'),
        gymMinutes: _validateDoubleReading(r['gym_mins'], min: 0, max: 1440, allowZero: true, recordedAt: now, label: 'Gym'),
        yogaMinutes: _validateDoubleReading(r['yoga_mins'], min: 0, max: 1440, allowZero: true, recordedAt: now, label: 'Yoga'),
        sportsMinutes: _validateDoubleReading(r['total_sports_mins'], min: 0, max: 1440, allowZero: true, recordedAt: now, label: 'Sports'),
        recordedAt: now,
        hasRecord: true,
      ),
      wellbeing: WellbeingInputs(
        sleepHours: _validateDoubleReading(r['sleep_hours'], min: 0, max: 24, allowZero: true, recordedAt: now, label: 'Sleep'),
        happinessMood: normalizeMood(r['mood_level'], recordedAt: now),
        hobbyLevel: normalizeHobbyLevel(r['hobby_frequency'], recordedAt: now),
        recordedAt: now,
        hasRecord: true,
      ),
      diet: DietInputs(
        onboardingFoodQuality: foodQuality == null
            ? const MetricReading.missing()
            : MetricReading.present(foodQuality.toLowerCase(), recordedAt: now),
        recordedAt: now,
        hasRecord: foodQuality != null,
      ),
      vitals: MedicalVitalsInputs(
        systolic: sysReading,
        diastolic: diaReading,
        sugar: _validateDoubleReading(r['sugar_fasting'], min: 20, max: 1000, allowZero: false, recordedAt: now, label: 'Sugar'),
        hb: _validateDoubleReading(r['hemoglobin'], min: 2.0, max: 25.0, allowZero: false, recordedAt: now, label: 'Hemoglobin'),
        pulse: _validateDoubleReading(r['heart_rate'], min: 25, max: 250, allowZero: false, recordedAt: now, label: 'Pulse'),
        gastricSeverity: normalizeGastricSeverity(r['gastric_status'], recordedAt: now),
        recordedAt: now,
        hasRecord: true,
      ),
      tongue: TongueInputs(
        color: normalizeTongueColor(r['tongue_color'], recordedAt: now),
        coating: normalizeTongueCoating(r['tongue_coating'], recordedAt: now),
        cracks: normalizeTongueCracks(r['tongue_cracks'], recordedAt: now),
        moisture: normalizeTongueMoisture(r['tongue_moisture'], recordedAt: now),
        shape: normalizeTongueShape(r['tongue_shape'], recordedAt: now),
        recordedAt: now,
        hasRecord: true,
      ),
    );
  }
}

