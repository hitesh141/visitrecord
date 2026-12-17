import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/visit.dart';
import 'visit_store.dart';

/// File-backed store that persists visits via write-to-temp, flush, and atomic
/// rename so an unexpected crash or battery loss cannot leave a half-written file.
class AtomicFileVisitStore implements VisitStore {
  AtomicFileVisitStore({
    Future<Directory> Function()? directoryProvider,
    this.fileName = 'visits_v1.json',
  }) : _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory;

  static const int _schemaVersion = 1;

  final Future<Directory> Function() _directoryProvider;
  final String fileName;

  /// Serializes writes so concurrent state transitions never race on the temp file.
  Future<void> _writeChain = Future<void>.value();

  Future<File> _resolveFile() async {
    final directory = await _directoryProvider();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return File(p.join(directory.path, fileName));
  }

  @override
  Future<List<Visit>> loadAll() async {
    await _writeChain;
    final file = await _resolveFile();
    if (!await file.exists()) {
      return const <Visit>[];
    }

    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) {
        return const <Visit>[];
      }
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final items = decoded['visits'] as List<dynamic>? ?? const <dynamic>[];
      return items
          .map((item) => Visit.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on FormatException {
      // Preserve corrupted file for diagnosis instead of crash-looping on startup.
      final backup = File('${file.path}.corrupt');
      if (await file.exists()) {
        await file.rename(backup.path);
      }
      return const <Visit>[];
    }
  }

  @override
  Future<void> saveAll(List<Visit> visits) {
    final snapshot = List<Visit>.unmodifiable(visits);
    final nextWrite = _writeChain.then((_) => _writeSnapshot(snapshot));
    _writeChain = nextWrite.catchError((_) {});
    return nextWrite;
  }

  Future<void> _writeSnapshot(List<Visit> visits) async {
    final file = await _resolveFile();
    final tempFile = File('${file.path}.tmp');

    final payload = jsonEncode(<String, dynamic>{
      'schemaVersion': _schemaVersion,
      'visits': visits.map((visit) => visit.toJson()).toList(growable: false),
    });

    await tempFile.writeAsString(payload, flush: true);
    await tempFile.rename(file.path);
  }
}
