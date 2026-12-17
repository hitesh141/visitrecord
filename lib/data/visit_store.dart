import '../models/visit.dart';

/// Persistence contract for storing and reloading field visits on device.
abstract class VisitStore {
  Future<List<Visit>> loadAll();
  Future<void> saveAll(List<Visit> visits);
}

/// Lightweight in-memory store used by unit and widget tests.
class InMemoryVisitStore implements VisitStore {
  InMemoryVisitStore([List<Visit>? seed])
    : _visits = List<Visit>.from(seed ?? const <Visit>[]);

  List<Visit> _visits;
  int saveCount = 0;

  @override
  Future<List<Visit>> loadAll() async => List<Visit>.unmodifiable(_visits);

  @override
  Future<void> saveAll(List<Visit> visits) async {
    saveCount += 1;
    _visits = List<Visit>.from(visits);
  }
}
