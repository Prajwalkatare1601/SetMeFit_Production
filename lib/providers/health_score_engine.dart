import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:setmefit/models/health_score_models.dart';
import 'package:setmefit/services/health_field_mapper.dart';
import 'package:setmefit/services/health_scoring_service.dart';
import 'package:setmefit/services/realtime_table_stream.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient? _tryGetSupabaseClient() {
  try {
    return Supabase.instance.client;
  } catch (_) {
    return null;
  }
}

/// Real-time stream for the authenticated user's target goals.
final userTargetsStreamProvider = StreamProvider<Map<String, dynamic>>((ref) {
  final client = _tryGetSupabaseClient();
  if (client == null) return Stream.value(<String, dynamic>{});

  final userId =
      ref.watch(authUserIdProvider).valueOrNull ?? client.auth.currentUser?.id;
  return resilientLatestRowStream(
    client: client,
    table: 'user_targets',
    userId: userId,
    filterCol: 'user_id',
  );
});

/// Tracks the currently authenticated user ID reactively so all score providers
/// re-scope on login and immediately clear cached state on sign-out or switch.
final authUserIdProvider = StreamProvider<String?>((ref) {
  final client = _tryGetSupabaseClient();
  if (client == null) return Stream.value(null);

  final auth = client.auth;
  final controller = StreamController<String?>();
  controller.add(auth.currentUser?.id);

  final sub = auth.onAuthStateChange.listen(
    (event) => controller.add(event.session?.user.id),
    onError: controller.addError,
  );

  ref.onDispose(() async {
    await sub.cancel();
    await controller.close();
  });
  return controller.stream.distinct();
});

/// 1. Initial onboarding score fallback from `setmefit.user_health_profiles`.
final initialHealthScoreProvider = FutureProvider<double?>((ref) async {
  final client = _tryGetSupabaseClient();
  if (client == null) return null;

  final userId =
      ref.watch(authUserIdProvider).valueOrNull ?? client.auth.currentUser?.id;
  if (userId == null) return null;

  try {
    final data = await client
        .schema('setmefit')
        .from('user_health_profiles')
        .select('health_score')
        .eq('id', userId)
        .maybeSingle();

    if (data == null || data['health_score'] == null) return null;
    final parsed = HealthFieldMapper.parseNullableDouble(data['health_score']);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  } catch (_) {
    return null;
  }
});

/// 2. Authoritative real-time health data stream scoped to the authenticated user.
///
/// Replaces `StreamZip` with independent per-table subscriptions across all 6
/// `setmefit` tables, waits for initial readiness, filters unbacked 0-kcal
/// `diet_logs`, and merges latest valid non-null `medical_vitals`.
final normalizedHealthDataProvider = StreamProvider<NormalizedHealthData>((
  ref,
) {
  final client = _tryGetSupabaseClient();
  if (client == null) {
    return Stream.value(const NormalizedHealthData());
  }

  final userId =
      ref.watch(authUserIdProvider).valueOrNull ?? client.auth.currentUser?.id;
  if (userId == null || userId.isEmpty) {
    return Stream.value(const NormalizedHealthData());
  }

  final controller = StreamController<NormalizedHealthData>();

  List<Map<String, dynamic>> activityRows = const [];
  List<Map<String, dynamic>> wellbeingRows = const [];
  List<Map<String, dynamic>> dietRows = const [];
  List<Map<String, dynamic>> vitalsRows = const [];
  List<Map<String, dynamic>> tongueRows = const [];
  List<Map<String, dynamic>> targetRows = const [];

  bool actReady = false;
  bool wbReady = false;
  bool dietReady = false;
  bool vitalsReady = false;
  bool tongueReady = false;
  bool targetsReady = false;

  void emitIfReady() {
    if (controller.isClosed) return;
    if (!(actReady &&
        wbReady &&
        dietReady &&
        vitalsReady &&
        tongueReady &&
        targetsReady)) {
      return;
    }
    controller.add(
      HealthFieldMapper.fromRawTables(
        userId: userId,
        activityRow: activityRows.isNotEmpty ? activityRows.first : null,
        wellbeingRow: wellbeingRows.isNotEmpty ? wellbeingRows.first : null,
        dietRows: dietRows,
        medicalVitalsRows: vitalsRows,
        tongueRow: tongueRows.isNotEmpty ? tongueRows.first : null,
        targetsRow: targetRows.isNotEmpty ? targetRows.first : null,
      ),
    );
  }

  StreamSubscription<List<Map<String, dynamic>>> subscribeTable({
    required String table,
    required List<String> primaryKey,
    String filterCol = 'user_id',
    String? orderCol,
    int limit = 1,
    required void Function(List<Map<String, dynamic>> rows) onRows,
  }) {
    final baseFilter = client
        .schema('setmefit')
        .from(table)
        .stream(primaryKey: primaryKey)
        .eq(filterCol, userId);

    final Stream<List<Map<String, dynamic>>> stream = orderCol != null
        ? baseFilter.order(orderCol, ascending: false).limit(limit)
        : baseFilter.limit(limit);

    return stream.listen(
      (rows) {
        onRows(rows);
        emitIfReady();
      },
      onError: (err, st) {
        if (!controller.isClosed) {
          controller.addError(err, st);
        }
      },
    );
  }

  final subs = <StreamSubscription<List<Map<String, dynamic>>>>[
    subscribeTable(
      table: 'activity_logs',
      primaryKey: const ['id'],
      orderCol: 'date',
      limit: 1,
      onRows: (rows) {
        activityRows = rows;
        actReady = true;
      },
    ),
    subscribeTable(
      table: 'wellbeing_logs',
      primaryKey: const ['id'],
      orderCol: 'log_date',
      limit: 1,
      onRows: (rows) {
        wellbeingRows = rows;
        wbReady = true;
      },
    ),
    subscribeTable(
      table: 'diet_logs',
      primaryKey: const ['id'],
      orderCol: 'log_date',
      limit: 14,
      onRows: (rows) {
        dietRows = rows;
        dietReady = true;
      },
    ),
    subscribeTable(
      table: 'medical_vitals',
      primaryKey: const ['id'],
      orderCol: 'updated_at',
      limit: 30,
      onRows: (rows) {
        vitalsRows = rows;
        vitalsReady = true;
      },
    ),
    subscribeTable(
      table: 'tongue_records',
      primaryKey: const ['id'],
      orderCol: 'timestamp',
      limit: 1,
      onRows: (rows) {
        tongueRows = rows;
        tongueReady = true;
      },
    ),
    subscribeTable(
      table: 'user_targets',
      primaryKey: const ['user_id'],
      limit: 1,
      onRows: (rows) {
        targetRows = rows;
        targetsReady = true;
      },
    ),
  ];

  ref.onDispose(() async {
    for (final sub in subs) {
      await sub.cancel();
    }
    await controller.close();
  });

  return controller.stream;
});

/// Compatibility StreamProvider exposing merged/normalized legacy maps for existing consumers and tests.
final healthDataStreamProvider = StreamProvider<Map<String, dynamic>>((ref) {
  final controller = StreamController<Map<String, dynamic>>();

  void emitFrom(AsyncValue<NormalizedHealthData> state) {
    if (controller.isClosed) return;
    state.when(
      data: (normalized) => controller.add(normalized.toLegacyCombinedMap()),
      error: (err, st) => controller.addError(err, st),
      loading: () {},
    );
  }

  emitFrom(ref.read(normalizedHealthDataProvider));
  ref.listen<AsyncValue<NormalizedHealthData>>(
    normalizedHealthDataProvider,
    (_, next) => emitFrom(next),
  );

  ref.onDispose(() async {
    await controller.close();
  });

  return controller.stream;
});

/// 3. Detailed authoritative scoring breakdown (Dashboard, Wheel, Report, PDF, Profile).
final healthScoreBreakdownProvider = Provider<AsyncValue<HealthScoreBreakdown>>(
  (ref) {
    final dataAsync = ref.watch(normalizedHealthDataProvider);
    final initialAsync = ref.watch(initialHealthScoreProvider);

    return dataAsync.when(
      loading: () => const AsyncValue.loading(),
      error: (err, stack) => AsyncValue.error(err, stack),
      data: (normalized) {
        if (normalized.hasAnyLogs) {
          return AsyncValue.data(HealthScoringService.evaluate(normalized));
        }
        return initialAsync.when(
          loading: () => const AsyncValue.loading(),
          error: (_, __) =>
              AsyncValue.data(HealthScoringService.evaluate(normalized)),
          data: (initialScore) => AsyncValue.data(
            HealthScoringService.evaluate(
              normalized,
              initialProfileScore: initialScore,
            ),
          ),
        );
      },
    );
  },
);

/// 4. Pillar scores map delegating strictly to [HealthScoringService].
final pillarScoresProvider =
    Provider.family<Map<String, double>, Map<String, dynamic>>((ref, data) {
      return HealthScoringService.evaluateRawMap(data).pillarMap;
    });

/// 5. Unified Final Score Provider.
final finalScoreProvider = Provider<AsyncValue<double?>>((ref) {
  return ref
      .watch(healthScoreBreakdownProvider)
      .whenData((breakdown) => breakdown.finalScore);
});
