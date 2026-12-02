import 'package:domain_models/domain_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/networking/supabase_client.dart';
import '../../data/datasources/pr_remote_datasource.dart';
import '../../data/repositories/pr_repository_impl.dart';
import '../../domain/repositories/pr_repository.dart';

final prRepositoryProvider = Provider<PrRepository>((ref) {
  final supabase = ref.watch(supabaseProvider);
  return PrRepositoryImpl(PrRemoteDatasource(supabase));
});

/// Direct datasource access for mutations (create/delete).
final prRemoteProvider = Provider<PrRemoteDatasource>((ref) {
  return PrRemoteDatasource(ref.watch(supabaseProvider));
});

/// All records (full history), newest first.
final prListProvider = FutureProvider<List<PersonalRecord>>((ref) {
  final repo = ref.watch(prRepositoryProvider);
  return repo.list();
});

/// The CURRENT BEST record per (exercise, record_type), derived from the full
/// history. Used by the Progreso summary list so it shows one card per lift
/// instead of every historical registration. For `min_time` lower is better;
/// for every other type higher is better. Ties break on the most recent date.
final prBestListProvider = FutureProvider<List<PersonalRecord>>((ref) async {
  final all = await ref.watch(prListProvider.future);
  final best = <String, PersonalRecord>{};
  for (final r in all) {
    final key = '${r.exerciseId}|${r.recordType}';
    final current = best[key];
    if (current == null || _isBetter(r, current)) {
      best[key] = r;
    }
  }
  final list = best.values.toList()
    ..sort((a, b) => b.achievedAt.compareTo(a.achievedAt));
  return list;
});

bool _isBetter(PersonalRecord candidate, PersonalRecord current) {
  final lowerIsBetter = candidate.recordType == 'min_time';
  if (candidate.valueNumeric == current.valueNumeric) {
    return candidate.achievedAt.isAfter(current.achievedAt);
  }
  return lowerIsBetter
      ? candidate.valueNumeric < current.valueNumeric
      : candidate.valueNumeric > current.valueNumeric;
}

final prByExerciseProvider =
    FutureProvider.family<List<PersonalRecord>, String>((ref, exerciseId) {
  final repo = ref.watch(prRepositoryProvider);
  return repo.byExercise(exerciseId);
});
