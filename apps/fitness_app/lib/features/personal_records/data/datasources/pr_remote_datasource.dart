import 'package:supabase_flutter/supabase_flutter.dart';

class PrRemoteDatasource {
  final SupabaseClient _supabase;
  PrRemoteDatasource(this._supabase);

  Future<List<Map<String, dynamic>>> list() async {
    final userId = _supabase.auth.currentUser!.id;
    return await _supabase
        .from('personal_records')
        .select('*, exercise:exercises(*)')
        .eq('athlete_id', userId)
        .order('achieved_at', ascending: false);
  }

  Future<List<Map<String, dynamic>>> byExercise(String exerciseId) async {
    final userId = _supabase.auth.currentUser!.id;
    return await _supabase
        .from('personal_records')
        .select('*, exercise:exercises(*)')
        .eq('athlete_id', userId)
        .eq('exercise_id', exerciseId)
        .order('achieved_at', ascending: false);
  }

  /// Inserts a NEW record. We no longer upsert on
  /// (athlete_id, exercise_id, record_type): each registration is its own row so
  /// the full history is kept (the "current best" is derived at read time). The
  /// unique constraint was removed in migration 038.
  Future<Map<String, dynamic>> create(Map<String, dynamic> body) async {
    body['athlete_id'] = _supabase.auth.currentUser!.id;
    return await _supabase
        .from('personal_records')
        .insert(body)
        .select('*, exercise:exercises(*)')
        .single();
  }

  /// Updates an existing record (edit a previously-registered RM). Only the
  /// provided fields are changed; athlete_id/exercise_id are never reassigned.
  Future<Map<String, dynamic>> update(
    String id,
    Map<String, dynamic> body,
  ) async {
    final patch = {...body}
      ..remove('athlete_id')
      ..remove('id');
    return await _supabase
        .from('personal_records')
        .update(patch)
        .eq('id', id)
        .select('*, exercise:exercises(*)')
        .single();
  }

  Future<void> delete(String id) async {
    await _supabase.from('personal_records').delete().eq('id', id);
  }
}
