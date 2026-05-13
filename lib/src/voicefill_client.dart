import 'dart:io';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'voicefill_recorder.dart';
import 'voicefill_recording.dart';
import 'voicefill_exception.dart';

class VoiceFill {
  final String? _customStoragePath;
  final VoiceFillRecorder _recorder;
  String? _resolvedStoragePath;

  VoiceFill({String? storagePath})
      : _customStoragePath = storagePath,
        _recorder = VoiceFillRecorder();

  @visibleForTesting
  VoiceFill.withRecorder({
    String? storagePath,
    required VoiceFillRecorder recorder,
  })  : _customStoragePath = storagePath,
        _recorder = recorder;

  Stream<RecordingState> get stateStream => _recorder.stateStream;
  RecordingState get state => _recorder.state;
  bool get isRecording => _recorder.isRecording;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<String> get storagePath async {
    if (_resolvedStoragePath != null) return _resolvedStoragePath!;
    if (_customStoragePath != null) {
      _resolvedStoragePath = _customStoragePath;
    } else {
      final tempDir = await getTemporaryDirectory();
      _resolvedStoragePath = p.join(tempDir.path, 'voicefill');
    }
    await Directory(_resolvedStoragePath!).create(recursive: true);
    return _resolvedStoragePath!;
  }

  Future<void> startRecording() async {
    final dir = await storagePath;
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:\.]'), '-');
    final path = p.join(dir, 'recording_$timestamp.m4a');
    await _recorder.start(path);
  }

  Future<VoiceFillRecording> stopRecording() async {
    final path = await _recorder.stop();
    if (path == null) {
      throw const RecordingException('Recording failed — no file produced');
    }
    return VoiceFillRecording(path: path);
  }

  Future<List<VoiceFillRecording>> listRecordings() async {
    final dir = Directory(await storagePath);
    if (!dir.existsSync()) return [];
    final entities = dir.listSync();
    return entities
        .whereType<File>()
        .where((f) => f.path.endsWith('.m4a'))
        .map((f) => VoiceFillRecording(path: f.path))
        .toList();
  }

  Future<List<VoiceFillRecording>> pendingRecordings() async {
    final all = await listRecordings();
    return all.where((r) => r.isPending).toList();
  }

  Future<StorageInfo> storageInfo() async {
    final recordings = await pendingRecordings();
    int totalBytes = 0;
    for (final r in recordings) {
      totalBytes += await r.sizeBytes;
    }
    return StorageInfo(
      path: await storagePath,
      fileCount: recordings.length,
      totalBytes: totalBytes,
    );
  }

  Future<void> clearRecordings() async {
    final dir = Directory(await storagePath);
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
      await dir.create(recursive: true);
    }
  }

  Future<void> dispose() async {
    await _recorder.dispose();
  }
}

class StorageInfo {
  final String path;
  final int fileCount;
  final int totalBytes;

  const StorageInfo({
    required this.path,
    required this.fileCount,
    required this.totalBytes,
  });

  bool get isClean => fileCount == 0;
}
