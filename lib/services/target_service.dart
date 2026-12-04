import 'package:supabase_flutter/supabase_flutter.dart';
import 'realtime_table_stream.dart';

class TargetService {
  final _supabase = Supabase.instance.client;

  Future<void> upsertTargets({
    required double calories,
    required double sleep,
    required double steps,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase.schema('setmefit').from('user_targets').upsert({
      'user_id': user.id,
      'target_calories': calories,
      'target_sleep': sleep,
      'target_steps': steps,
      'updated_at': DateTime.now().toIso8601String(), // Supabase handles IST if configured
    });
  }

  // Stream to listen to real-time changes safely
  Stream<Map<String, dynamic>> watchTargets() {
    final user = _supabase.auth.currentUser;
    return resilientLatestRowStream(
      client: _supabase,
      table: 'user_targets',
      userId: user?.id,
      filterCol: 'user_id',
    );
  }
}