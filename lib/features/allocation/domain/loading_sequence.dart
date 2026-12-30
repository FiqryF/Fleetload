import 'allocation_models.dart';
import 'packing_validator.dart';

/// Assigns deterministic `loadingOrder` (1..N) respecting support dependencies.
///
/// Priority within the Kahn topological ready queue:
/// 1. Lower `positionYCm` first
/// 2. Deeper / frontward `positionZCm` first (`z = 0` is front bulkhead)
/// 3. Smaller `positionXCm` first
/// 4. Lexical `placementId` tie-breaker.
///
/// Note: This establishes support-dependency validity (every supporter is loaded
/// before every unit resting on it), not a full robotic insertion-path collision
/// simulation.
List<PlacedCargoUnit> assignLoadingSequence(List<PlacedCargoUnit> units) {
  final count = units.length;
  if (count == 0) return const [];

  final indegree = List<int>.filled(count, 0);
  final dependents = List<List<int>>.generate(count, (_) => <int>[]);

  for (var i = 0; i < count; i++) {
    final unit = units[i];
    if (unit.positionYCm == 0) continue;
    for (var j = 0; j < count; j++) {
      if (i == j) continue;
      final sup = units[j];
      if (sup.maxYCm != unit.positionYCm) continue;
      final ox = intervalOverlap(
        unit.positionXCm,
        unit.maxXCm,
        sup.positionXCm,
        sup.maxXCm,
      );
      if (ox == 0) continue;
      final oz = intervalOverlap(
        unit.positionZCm,
        unit.maxZCm,
        sup.positionZCm,
        sup.maxZCm,
      );
      if (oz == 0) continue;
      dependents[j].add(i);
      indegree[i]++;
    }
  }

  int compareReady(int a, int b) {
    final ua = units[a];
    final ub = units[b];
    final byY = ua.positionYCm.compareTo(ub.positionYCm);
    if (byY != 0) return byY;
    final byZ = ua.positionZCm.compareTo(ub.positionZCm);
    if (byZ != 0) return byZ;
    final byX = ua.positionXCm.compareTo(ub.positionXCm);
    if (byX != 0) return byX;
    return ua.placementId.compareTo(ub.placementId);
  }

  final ready = <int>[
    for (var i = 0; i < count; i++)
      if (indegree[i] == 0) i,
  ]..sort(compareReady);

  final ordered = <PlacedCargoUnit>[];
  while (ready.isNotEmpty) {
    final next = ready.removeAt(0);
    ordered.add(units[next].copyWith(loadingOrder: ordered.length + 1));
    var added = false;
    for (final dep in dependents[next]) {
      indegree[dep]--;
      if (indegree[dep] == 0) {
        ready.add(dep);
        added = true;
      }
    }
    if (added) ready.sort(compareReady);
  }

  if (ordered.length != count) {
    throw StateError('Siklus dependensi penopang terdeteksi saat mengurutkan muatan.');
  }
  return ordered;
}
