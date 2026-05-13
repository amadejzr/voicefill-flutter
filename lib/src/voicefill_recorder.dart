import 'dart:async';
import 'package:record/record.dart';
import 'voicefill_exception.dart';

enum RecordingState { idle, recording }

class VoiceFillRecorder {
  final AudioRecorder _recorder;
  final _stateController = StreamController<RecordingState>.broadcast();

  RecordingState _state = RecordingState.idle;

  VoiceFillRecorder() : _recorder = AudioRecorder();

  VoiceFillRecorder.withRecorder(this._recorder);

  Stream<RecordingState> get stateStream => _stateController.stream;
  RecordingState get state => _state;
  bool get isRecording => _state == RecordingState.recording;

  Future<bool> hasPermission() => _recorder.hasPermission();

  Future<void> start(String path) async {
    if (_state == RecordingState.recording) {
      throw const RecordingException('Already recording');
    }

    final granted = await _recorder.hasPermission();
    if (!granted) {
      throw const PermissionException('Microphone permission not granted');
    }

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );
    _state = RecordingState.recording;
    _stateController.add(_state);
  }

  Future<String?> stop() async {
    if (_state != RecordingState.recording) {
      throw const RecordingException('Not currently recording');
    }

    final path = await _recorder.stop();
    _state = RecordingState.idle;
    _stateController.add(_state);
    return path;
  }

  Future<void> dispose() async {
    await _recorder.dispose();
    await _stateController.close();
  }
}
