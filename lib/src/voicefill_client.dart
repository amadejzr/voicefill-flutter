import 'dart:convert';
import 'dart:io';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'voicefill_recorder.dart';
import 'voicefill_recording.dart';
import 'voicefill_request.dart';
import 'voicefill_result.dart';
import 'voicefill_tools.dart';
import 'voicefill_exception.dart';

enum StorageLocation { applicationSupport, documents, temporary }

class VoiceFill {
  final String? _customStoragePath;
  final StorageLocation _storageLocation;
  final VoiceFillRecorder _recorder;
  final VoiceFillSender? _sender;
  final String _fileFieldName;
  final ClientToolRegistry _tools = ClientToolRegistry();
  String? _resolvedStoragePath;

  VoiceFill({
    String? storagePath,
    StorageLocation storageLocation = StorageLocation.applicationSupport,
    VoiceFillSender? sender,
    String fileFieldName = 'audio',
  })  : _customStoragePath = storagePath,
        _storageLocation = storageLocation,
        _sender = sender,
        _fileFieldName = fileFieldName,
        _recorder = VoiceFillRecorder();

  @visibleForTesting
  VoiceFill.withRecorder({
    String? storagePath,
    StorageLocation storageLocation = StorageLocation.applicationSupport,
    required VoiceFillRecorder recorder,
    VoiceFillSender? sender,
    String fileFieldName = 'audio',
  })  : _customStoragePath = storagePath,
        _storageLocation = storageLocation,
        _sender = sender,
        _fileFieldName = fileFieldName,
        _recorder = recorder;

  /// Registers an on-device handler invoked when the model asks for [name].
  void onClientTool(String name, ClientToolHandler handler) {
    _tools.register(name, handler);
  }

  Stream<RecordingState> get stateStream => _recorder.stateStream;
  RecordingState get state => _recorder.state;
  bool get isRecording => _recorder.isRecording;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<String> get storagePath async {
    if (_resolvedStoragePath != null) return _resolvedStoragePath!;
    if (_customStoragePath != null) {
      _resolvedStoragePath = _customStoragePath;
    } else {
      final baseDir = switch (_storageLocation) {
        StorageLocation.applicationSupport =>
          await getApplicationSupportDirectory(),
        StorageLocation.documents => await getApplicationDocumentsDirectory(),
        StorageLocation.temporary => await getTemporaryDirectory(),
      };
      _resolvedStoragePath = p.join(baseDir.path, 'voicefill');
    }
    await Directory(_resolvedStoragePath!).create(recursive: true);
    return _resolvedStoragePath!;
  }

  /// Starts a recording. When [path] is given, writes to that exact absolute
  /// path (the developer owns it, and it lives outside the managed queue);
  /// otherwise writes an auto-timestamped file into the managed storage root.
  Future<void> startRecording({String? path}) async {
    if (path != null) {
      await _recorder.start(path);
      return;
    }
    final dir = await storagePath;
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(RegExp(r'[:\.]'), '-');
    final generated = p.join(dir, 'recording_$timestamp.m4a');
    await _recorder.start(generated);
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
    return dir
        .listSync(recursive: true)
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
    for (final recording in await listRecordings()) {
      await recording.delete();
    }
  }

  /// Sends one [recording] to the backend through the configured sender,
  /// driving any client-tool round-trip to completion, and decodes the
  /// structured reply via [decode].
  ///
  /// On success the recording is marked processed (removed from the offline
  /// queue); on any failure it is left in place so it can be retried later.
  ///
  /// [tools] defaults to the registered [onClientTool] names. [context] is sent
  /// as a JSON string; [language] as-is. The client-tool round-trip is bounded
  /// by [maxRounds].
  Future<VoiceFillResult<T>> send<T>(
    VoiceFillRecording recording, {
    required T Function(Map<String, dynamic>) decode,
    String? endpoint,
    List<String>? tools,
    Map<String, dynamic>? context,
    String? language,
    int maxRounds = 5,
  }) async {
    final sender = _sender;
    if (sender == null) {
      throw const SendException('No sender configured — pass one to VoiceFill().');
    }

    final fields = <String, String>{};
    final requestedTools = tools ?? _tools.names;
    if (requestedTools.isNotEmpty) fields['tools'] = requestedTools.join(',');
    if (language != null) fields['language'] = language;
    if (context != null) fields['context'] = jsonEncode(context);

    final bytes = await recording.readAsBytes();
    var reply = await _invoke(
      sender,
      VoiceFillRequest.fill(
        audioBytes: bytes,
        fileName: recording.fileName,
        mimeType: recording.mimeType,
        fileFieldName: _fileFieldName,
        fields: fields,
        endpoint: endpoint,
      ),
    );

    var transcript = '';
    var rounds = 0;
    while (true) {
      final replyTranscript = reply['transcript'];
      if (transcript.isEmpty && replyTranscript is String) {
        transcript = replyTranscript;
      }

      final status = reply['status'];
      final pausedForTools =
          status == 'needs_client_tools' ||
          (status == null && reply['continuationId'] != null);

      if (pausedForTools) {
        if (rounds >= maxRounds) {
          throw SendException(
            'Exceeded maxRounds ($maxRounds) of client-tool round-trips.',
          );
        }
        rounds++;
        final continuationId = reply['continuationId'];
        if (continuationId is! String) {
          throw const SendException(
            'needs_client_tools reply is missing a continuationId.',
          );
        }
        final calls = (reply['calls'] as List? ?? const [])
            .map((c) => (c as Map).cast<String, dynamic>())
            .toList();
        final results = await _tools.run(calls);
        reply = await _invoke(
          sender,
          VoiceFillRequest.resume(
            continuationId: continuationId,
            results: results,
            endpoint: endpoint,
          ),
        );
        continue;
      }

      // A plain extraction backend may return `{ data, transcript }` with no
      // status field — treat a data-bearing reply as completed.
      final data = reply['data'];
      if (status == 'completed' || (status == null && data is Map)) {
        if (data is! Map) {
          throw const SendException('Completed reply is missing a "data" object.');
        }
        await recording.markProcessed();
        return VoiceFillResult<T>(
          data: decode(data.cast<String, dynamic>()),
          transcript: transcript,
        );
      }

      throw SendException('Unrecognized response status: $status');
    }
  }

  Future<Map<String, dynamic>> _invoke(
    VoiceFillSender sender,
    VoiceFillRequest request,
  ) async {
    try {
      return await sender(request);
    } on VoiceFillException {
      rethrow;
    } catch (err) {
      throw SendException('Sender failed', err);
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
