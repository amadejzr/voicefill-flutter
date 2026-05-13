import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:record/record.dart';
import 'package:voicefill/src/voicefill_recorder.dart';
import 'package:voicefill/src/voicefill_exception.dart';

class MockAudioRecorder extends Mock implements AudioRecorder {}

void main() {
  late MockAudioRecorder mockRecorder;
  late VoiceFillRecorder recorder;

  setUpAll(() {
    registerFallbackValue(const RecordConfig());
  });

  setUp(() {
    mockRecorder = MockAudioRecorder();
    recorder = VoiceFillRecorder.withRecorder(mockRecorder);
    when(() => mockRecorder.dispose()).thenAnswer((_) async {});
  });

  tearDown(() async {
    await recorder.dispose();
  });

  group('VoiceFillRecorder', () {
    test('initial state is idle', () {
      expect(recorder.state, RecordingState.idle);
      expect(recorder.isRecording, false);
    });

    test('hasPermission delegates to AudioRecorder', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);

      final result = await recorder.hasPermission();
      expect(result, true);
      verify(() => mockRecorder.hasPermission()).called(1);
    });

    test('start transitions to recording state', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);
      when(() => mockRecorder.start(any(), path: any(named: 'path')))
          .thenAnswer((_) async {});

      await recorder.start('/tmp/test.m4a');

      expect(recorder.state, RecordingState.recording);
      expect(recorder.isRecording, true);
    });

    test('start throws PermissionException when not granted', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => false);

      expect(
        () => recorder.start('/tmp/test.m4a'),
        throwsA(isA<PermissionException>()),
      );
    });

    test('start throws RecordingException when already recording', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);
      when(() => mockRecorder.start(any(), path: any(named: 'path')))
          .thenAnswer((_) async {});

      await recorder.start('/tmp/test.m4a');

      expect(
        () => recorder.start('/tmp/test2.m4a'),
        throwsA(isA<RecordingException>()),
      );
    });

    test('stop returns path and transitions to idle', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);
      when(() => mockRecorder.start(any(), path: any(named: 'path')))
          .thenAnswer((_) async {});
      when(() => mockRecorder.stop()).thenAnswer((_) async => '/tmp/test.m4a');

      await recorder.start('/tmp/test.m4a');
      final path = await recorder.stop();

      expect(path, '/tmp/test.m4a');
      expect(recorder.state, RecordingState.idle);
      expect(recorder.isRecording, false);
    });

    test('stop throws when not recording', () {
      expect(
        () => recorder.stop(),
        throwsA(isA<RecordingException>()),
      );
    });

    test('stateStream emits state changes', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);
      when(() => mockRecorder.start(any(), path: any(named: 'path')))
          .thenAnswer((_) async {});
      when(() => mockRecorder.stop()).thenAnswer((_) async => '/tmp/test.m4a');

      final statesFuture = expectLater(
        recorder.stateStream,
        emitsInOrder([RecordingState.recording, RecordingState.idle]),
      );

      await recorder.start('/tmp/test.m4a');
      await recorder.stop();

      await statesFuture;
    });
  });
}
