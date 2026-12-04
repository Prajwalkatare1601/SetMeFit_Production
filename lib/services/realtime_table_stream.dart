import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

int _realtimeChannelSequence = 0;

/// Streams the latest row for [userId] from [schema].[table] using Supabase
/// Realtime (`onPostgresChanges`) paired with an initial REST snapshot.
///
/// - Never subscribes when [userId] is null or empty.
/// - Properly unsubscribes and removes the [RealtimeChannel] on cancellation.
/// - Handles `channelError` / `timedOut` gracefully without emitting uncaught
///   [RealtimeSubscribeException] errors to the UI.
Stream<Map<String, dynamic>> resilientLatestRowStream({
  required SupabaseClient client,
  required String table,
  required String? userId,
  String schema = 'setmefit',
  String filterCol = 'user_id',
  String? orderCol,
}) {
  if (userId == null || userId.trim().isEmpty) {
    return Stream.value(<String, dynamic>{});
  }

  final String uid = userId.trim();
  late StreamController<Map<String, dynamic>> controller;
  RealtimeChannel? channel;
  Timer? retryTimer;
  bool disposed = false;
  bool wasSubscribed = false;
  int retryAttempts = 0;

  Future<void> fetchLatest() async {
    if (disposed) return;
    try {
      dynamic query = client.schema(schema).from(table).select().eq(filterCol, uid);
      if (orderCol != null && orderCol.isNotEmpty) {
        query = query.order(orderCol, ascending: false);
      }
      final dynamic row = await query.limit(1).maybeSingle();
      if (disposed || controller.isClosed) return;
      controller.add(
        row is Map<String, dynamic>
            ? row
            : (row is Map ? Map<String, dynamic>.from(row) : <String, dynamic>{}),
      );
    } catch (e) {
      debugPrint('Supabase REST fetch error ($schema.$table): $e');
      if (!disposed && !controller.isClosed) {
        // Emit empty map fallback so StreamZip/combineLatest never stalls.
        controller.add(<String, dynamic>{});
      }
    }
  }

  void subscribeChannel() {
    if (disposed) return;
    final topic = 'setmefit_${table}_${uid}_${++_realtimeChannelSequence}';
    final ch = client.channel(topic);
    channel = ch;

    ch
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: schema,
          table: table,
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: filterCol,
            value: uid,
          ),
          callback: (payload) {
            if (disposed) return;
            if (payload.eventType == PostgresChangeEvent.delete) {
              unawaited(fetchLatest());
              return;
            }
            if (orderCol == null && payload.newRecord.isNotEmpty) {
              if (!controller.isClosed) {
                controller.add(Map<String, dynamic>.from(payload.newRecord));
              }
            } else {
              unawaited(fetchLatest());
            }
          },
        )
        .subscribe((status, [error]) {
          if (disposed) return;
          switch (status) {
            case RealtimeSubscribeStatus.subscribed:
              retryAttempts = 0;
              if (wasSubscribed) {
                unawaited(fetchLatest());
              }
              wasSubscribed = true;
            case RealtimeSubscribeStatus.channelError:
            case RealtimeSubscribeStatus.timedOut:
              debugPrint(
                'Realtime ${status.name} for $schema.$table ($filterCol=$uid): $error',
              );
              final errMsg = error?.toString() ?? '';
              final isConfigError = errMsg.contains('Unable to subscribe to changes') ||
                  errMsg.contains('Please check Realtime is enabled');
              if (!isConfigError && retryAttempts < 3) {
                retryAttempts++;
                retryTimer?.cancel();
                retryTimer = Timer(Duration(seconds: 5 * retryAttempts), () {
                  if (disposed) return;
                  final current = channel;
                  channel = null;
                  if (current != null) {
                    unawaited(client.removeChannel(current));
                  }
                  subscribeChannel();
                });
              }
            case RealtimeSubscribeStatus.closed:
              break;
          }
        });
  }

  controller = StreamController<Map<String, dynamic>>(
    onListen: () {
      unawaited(fetchLatest());
      subscribeChannel();
    },
    onCancel: () async {
      disposed = true;
      retryTimer?.cancel();
      final ch = channel;
      channel = null;
      if (ch != null) {
        try {
          await client.removeChannel(ch);
        } catch (e) {
          debugPrint('Error removing Realtime channel ($schema.$table): $e');
        }
      }
      if (!controller.isClosed) {
        await controller.close();
      }
    },
  );

  return controller.stream;
}

/// Combines multiple streams, emitting a new list whenever ANY stream emits an
/// update once every stream has provided its initial value.
Stream<List<T>> combineLatestList<T>(List<Stream<T>> streams) {
  if (streams.isEmpty) return Stream.value(<T>[]);

  late StreamController<List<T>> controller;
  final List<StreamSubscription<T>> subscriptions = [];

  controller = StreamController<List<T>>(
    onListen: () {
      final values = List<T?>.filled(streams.length, null);
      final hasValue = List<bool>.filled(streams.length, false);
      int completedCount = 0;

      for (int i = 0; i < streams.length; i++) {
        final sub = streams[i].listen(
          (value) {
            values[i] = value;
            hasValue[i] = true;
            if (hasValue.every((ready) => ready) && !controller.isClosed) {
              controller.add(values.cast<T>().toList(growable: false));
            }
          },
          onError: (Object err, StackTrace st) {
            if (!controller.isClosed) {
              controller.addError(err, st);
            }
          },
          onDone: () {
            completedCount++;
            if (completedCount == streams.length && !controller.isClosed) {
              unawaited(controller.close());
            }
          },
        );
        subscriptions.add(sub);
      }
    },
    onCancel: () async {
      for (final sub in subscriptions) {
        await sub.cancel();
      }
      subscriptions.clear();
    },
  );

  return controller.stream;
}
