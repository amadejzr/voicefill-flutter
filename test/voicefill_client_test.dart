import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:voicefill/src/voicefill_client.dart';
import 'package:voicefill/src/voicefill_recorder.dart';
import 'package:voicefill/src/voicefill_exception.dart';

class MockVoiceFillRecorder extends Mock implements VoiceFillRecorder {}

class FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => '$root/support';

  @override
  Future<String?> getApplicationDocumentsPath() async => '$root/documents';

  @override
  Future<String?> getTemporaryPath() async => '$root/temp';
}

void main() {
  late MockVoiceFillRecorder mockRecorder;
  late String testStoragePath;

  setUp(() {
    mockRecorder = MockVoiceFillRecorder();
    testStoragePath =
        '${Directory.systemTemp.path}/voicefill_test_${DateTime.now().millisecondsSinceEpoch}';
    PathProviderPlatform.instance = FakePathProvider(testStoragePath);
    when(() => mockRecorder.stateStream)
        .thenAnswer((_) => const Stream.empty());
    when(() => mockRecorder.state).thenReturn(RecordingState.idle);
    when(() => mockRecorder.isRecording).thenReturn(false);
    when(() => mockRecorder.dispose()).thenAnswer((_) async {});
  });

  tearDown(() {
    final dir = Directory(testStoragePath);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  group('VoiceFill', () {
    test('uses custom storage path', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      expect(await vf.storagePath, testStoragePath);
      await vf.dispose();
    });

    test('startRecording creates file in storage dir and delegates to recorder',
        () async {
      when(() => mockRecorder.start(any())).thenAnswer((_) async {});

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      await vf.startRecording();

      final captured =
          verify(() => mockRecorder.start(captureAny())).captured;
      expect(captured.single as String, startsWith(testStoragePath));
      expect(captured.single as String, endsWith('.m4a'));
      await vf.dispose();
    });

    test('startRecording uses the developer-supplied path verbatim', () async {
      when(() => mockRecorder.start(any())).thenAnswer((_) async {});

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      const customPath = '/custom/place/order-7.m4a';
      await vf.startRecording(path: customPath);

      final captured =
          verify(() => mockRecorder.start(captureAny())).captured;
      expect(captured.single as String, customPath);
      await vf.dispose();
    });

    test('stopRecording returns VoiceFillRecording', () async {
      when(() => mockRecorder.start(any())).thenAnswer((_) async {});
      when(() => mockRecorder.stop())
          .thenAnswer((_) async => '$testStoragePath/test.m4a');

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      await vf.startRecording();
      final recording = await vf.stopRecording();

      expect(recording.path, '$testStoragePath/test.m4a');
      await vf.dispose();
    });

    test('stopRecording throws when recorder returns null', () async {
      when(() => mockRecorder.start(any())).thenAnswer((_) async {});
      when(() => mockRecorder.stop()).thenAnswer((_) async => null);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      await vf.startRecording();
      expect(() => vf.stopRecording(), throwsA(isA<RecordingException>()));
      await vf.dispose();
    });

    test('listRecordings returns only m4a files in storage dir', () async {
      final dir = Directory(testStoragePath);
      await dir.create(recursive: true);
      await File('$testStoragePath/recording_1.m4a').writeAsBytes([1]);
      await File('$testStoragePath/recording_2.m4a').writeAsBytes([2]);
      await File('$testStoragePath/notes.txt').writeAsBytes([3]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final recordings = await vf.listRecordings();
      expect(recordings.length, 2);
      expect(recordings.every((r) => r.path.endsWith('.m4a')), true);
      await vf.dispose();
    });

    test('listRecordings returns empty list when no recordings', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final recordings = await vf.listRecordings();
      expect(recordings, isEmpty);
      await vf.dispose();
    });

    test('clearRecordings deletes all files but keeps directory', () async {
      final dir = Directory(testStoragePath);
      await dir.create(recursive: true);
      await File('$testStoragePath/recording_1.m4a').writeAsBytes([1]);
      await File('$testStoragePath/recording_2.m4a').writeAsBytes([2]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      await vf.clearRecordings();

      final recordings = await vf.listRecordings();
      expect(recordings, isEmpty);
      expect(dir.existsSync(), true);
      await vf.dispose();
    });

    test('listRecordings finds m4a files nested in sub-folders', () async {
      await Directory('$testStoragePath/orders').create(recursive: true);
      await File('$testStoragePath/top.m4a').writeAsBytes([1]);
      await File('$testStoragePath/orders/nested.m4a').writeAsBytes([2]);
      await File('$testStoragePath/orders/notes.txt').writeAsBytes([3]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final recordings = await vf.listRecordings();
      expect(recordings.length, 2);
      expect(recordings.every((r) => r.path.endsWith('.m4a')), true);
      await vf.dispose();
    });

    test('clearRecordings deletes managed m4a files but spares other files',
        () async {
      await Directory('$testStoragePath/orders').create(recursive: true);
      await File('$testStoragePath/top.m4a').writeAsBytes([1]);
      await File('$testStoragePath/orders/nested.m4a').writeAsBytes([2]);
      await File('$testStoragePath/keep.txt').writeAsBytes([3]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      await vf.clearRecordings();

      expect(await vf.listRecordings(), isEmpty);
      expect(File('$testStoragePath/keep.txt').existsSync(), true);
      expect(Directory(testStoragePath).existsSync(), true);
      await vf.dispose();
    });

    test('hasPermission delegates to recorder', () async {
      when(() => mockRecorder.hasPermission()).thenAnswer((_) async => true);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      expect(await vf.hasPermission(), true);
      await vf.dispose();
    });

    test('exposes state and stateStream from recorder', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      expect(vf.state, RecordingState.idle);
      expect(vf.isRecording, false);
      await vf.dispose();
    });

    test('pendingRecordings returns only files that exist on disk', () async {
      final dir = Directory(testStoragePath);
      await dir.create(recursive: true);
      await File('$testStoragePath/recording_1.m4a').writeAsBytes([1, 2]);
      await File('$testStoragePath/recording_2.m4a').writeAsBytes([3, 4, 5]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final pending = await vf.pendingRecordings();
      expect(pending.length, 2);
      expect(pending.every((r) => r.isPending), true);
      await vf.dispose();
    });

    test('pendingRecordings returns empty list after all are processed',
        () async {
      final dir = Directory(testStoragePath);
      await dir.create(recursive: true);
      await File('$testStoragePath/recording_1.m4a').writeAsBytes([1]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final pending = await vf.pendingRecordings();
      expect(pending.length, 1);

      await pending.first.markProcessed();

      final afterProcessed = await vf.pendingRecordings();
      expect(afterProcessed, isEmpty);
      await vf.dispose();
    });

    test('storageInfo returns correct fileCount and byte total', () async {
      final dir = Directory(testStoragePath);
      await dir.create(recursive: true);
      await File('$testStoragePath/recording_1.m4a').writeAsBytes([1, 2, 3]);
      await File('$testStoragePath/recording_2.m4a').writeAsBytes([4, 5]);

      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final info = await vf.storageInfo();
      expect(info.path, testStoragePath);
      expect(info.fileCount, 2);
      expect(info.totalBytes, 5);
      expect(info.isClean, false);
      await vf.dispose();
    });

    test('storageInfo isClean is true when no files remain', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
      );

      final info = await vf.storageInfo();
      expect(info.fileCount, 0);
      expect(info.totalBytes, 0);
      expect(info.isClean, true);
      await vf.dispose();
    });
  });

  group('VoiceFill storage location', () {
    test('defaults to application support directory', () async {
      final vf = VoiceFill.withRecorder(recorder: mockRecorder);
      expect(await vf.storagePath, '$testStoragePath/support/voicefill');
      await vf.dispose();
    });

    test('documents location resolves to documents directory', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storageLocation: StorageLocation.documents,
      );
      expect(await vf.storagePath, '$testStoragePath/documents/voicefill');
      await vf.dispose();
    });

    test('temporary location resolves to temporary directory', () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storageLocation: StorageLocation.temporary,
      );
      expect(await vf.storagePath, '$testStoragePath/temp/voicefill');
      await vf.dispose();
    });

    test('explicit storagePath takes precedence over storageLocation',
        () async {
      final vf = VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: testStoragePath,
        storageLocation: StorageLocation.documents,
      );
      expect(await vf.storagePath, testStoragePath);
      await vf.dispose();
    });
  });
}
