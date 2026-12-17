import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:setmefit/services/realtime_table_stream.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('combineLatestList emits whenever any single stream updates', () async {
    final c1 = StreamController<Map<String, dynamic>>();
    final c2 = StreamController<Map<String, dynamic>>();
    final emissions = <List<Map<String, dynamic>>>[];

    final sub = combineLatestList([c1.stream, c2.stream]).listen(emissions.add);

    c1.add({'steps': 1000});
    await Future<void>.delayed(Duration.zero);
    expect(emissions, isEmpty);

    c2.add({'total_calories': 500});
    await Future<void>.delayed(Duration.zero);
    expect(emissions.length, 1);
    expect(emissions[0][0]['steps'], 1000);
    expect(emissions[0][1]['total_calories'], 500);

    // Updating only c2 must immediately emit a new combined snapshot
    c2.add({'total_calories': 850});
    await Future<void>.delayed(Duration.zero);
    expect(emissions.length, 2);
    expect(emissions[1][0]['steps'], 1000);
    expect(emissions[1][1]['total_calories'], 850);

    await sub.cancel();
    await c1.close();
    await c2.close();
  });

  test('resilientLatestRowStream returns empty map immediately when userId is null or empty', () async {
    final client = SupabaseClient(
      'https://szjnitnglsxsneqvrrci.supabase.co',
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8',
    );

    final nullRes = await resilientLatestRowStream(
      client: client,
      table: 'diet_logs',
      userId: null,
    ).first;
    expect(nullRes, isEmpty);

    final emptyRes = await resilientLatestRowStream(
      client: client,
      table: 'diet_logs',
      userId: '   ',
    ).first;
    expect(emptyRes, isEmpty);

    await client.dispose();
  });

  test('resilientLatestRowStream handles diet_logs channelError without throwing and cleans up on cancel', () async {
    final client = SupabaseClient(
      'https://szjnitnglsxsneqvrrci.supabase.co',
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN6am5pdG5nbHN4c25lcXZycmNpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTUwMDQxNDAsImV4cCI6MjExMDU4MDE0MH0.P3WdaQ3gUGijHG2NjgnUqYkOXLGJnEEdOX-NYLjR5-8',
    );

    final events = <Map<String, dynamic>>[];
    final errors = <Object>[];

    final sub = resilientLatestRowStream(
      client: client,
      table: 'diet_logs',
      userId: '00000000-0000-0000-0000-000000000000',
      orderCol: 'log_date',
    ).listen(events.add, onError: errors.add);

    // Wait long enough for both REST fetch and Realtime channelError callback
    await Future<void>.delayed(const Duration(seconds: 4));

    expect(events, isNotEmpty);
    expect(errors, isEmpty);
    expect(client.getChannels().length, 1);

    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(client.getChannels(), isEmpty);

    await client.dispose();
  });
}
