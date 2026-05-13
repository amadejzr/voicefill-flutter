import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:voicefill/src/voicefill_recording.dart';

void main() {
  group('VoiceFillRecording', () {
    test('fileName extracts basename from path', () {
      const recording =
          VoiceFillRecording(path: '/tmp/voicefill/recording_2026-05-13.m4a');
      expect(recording.fileName, 'recording_2026-05-13.m4a');
    });

    test('mimeType returns audio/mp4', () {
      const recording = VoiceFillRecording(path: '/tmp/test.m4a');
      expect(recording.mimeType, 'audio/mp4');
    });

    test('exists returns false for non-existent file', () {
      const recording =
          VoiceFillRecording(path: '/tmp/does_not_exist_12345.m4a');
      expect(recording.exists, false);
    });

    test('readAsBytes reads file contents', () async {
      final tempFile =
          File('${Directory.systemTemp.path}/voicefill_test.m4a');
      await tempFile.writeAsBytes([1, 2, 3, 4]);

      final recording = VoiceFillRecording(path: tempFile.path);
      final bytes = await recording.readAsBytes();
      expect(bytes, [1, 2, 3, 4]);

      await tempFile.delete();
    });

    test('delete removes the file', () async {
      final tempFile =
          File('${Directory.systemTemp.path}/voicefill_delete_test.m4a');
      await tempFile.writeAsBytes([1, 2, 3]);

      final recording = VoiceFillRecording(path: tempFile.path);
      expect(recording.exists, true);

      await recording.delete();
      expect(recording.exists, false);
    });

    test('delete does nothing for non-existent file', () async {
      const recording =
          VoiceFillRecording(path: '/tmp/does_not_exist_99999.m4a');

      await recording.delete();
      expect(recording.exists, false);
    });
  });
}
