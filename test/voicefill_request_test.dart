import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:voicefill/src/voicefill_request.dart';

void main() {
  group('VoiceFillRequest.fill', () {
    test('builds a multipart request carrying audio and fields', () {
      final req = VoiceFillRequest.fill(
        audioBytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'rec.m4a',
        mimeType: 'audio/mp4',
        fields: const {'language': 'sl'},
      );

      expect(req.isResume, false);
      expect(req.audioBytes, [1, 2, 3]);
      expect(req.fileName, 'rec.m4a');
      expect(req.mimeType, 'audio/mp4');
      expect(req.fileFieldName, 'audio');
      expect(req.fields, {'language': 'sl'});
      expect(req.jsonBody, isNull);
    });

    test('fileFieldName can be overridden', () {
      final req = VoiceFillRequest.fill(
        audioBytes: Uint8List.fromList([1]),
        fileName: 'rec.m4a',
        mimeType: 'audio/mp4',
        fileFieldName: 'file',
      );

      expect(req.fileFieldName, 'file');
    });

    test('fields defaults to empty', () {
      final req = VoiceFillRequest.fill(
        audioBytes: Uint8List.fromList([1]),
        fileName: 'rec.m4a',
        mimeType: 'audio/mp4',
      );

      expect(req.fields, isEmpty);
    });

    test('endpoint defaults to null and can be set', () {
      final none = VoiceFillRequest.fill(
        audioBytes: Uint8List.fromList([1]),
        fileName: 'rec.m4a',
        mimeType: 'audio/mp4',
      );
      expect(none.endpoint, isNull);

      final routed = VoiceFillRequest.fill(
        audioBytes: Uint8List.fromList([1]),
        fileName: 'rec.m4a',
        mimeType: 'audio/mp4',
        endpoint: 'https://api.example.com/fill',
      );
      expect(routed.endpoint, 'https://api.example.com/fill');
    });
  });

  group('VoiceFillRequest.resume', () {
    test('builds a json resume request with continuationId and results', () {
      final req = VoiceFillRequest.resume(
        continuationId: 'cont-1',
        results: const [
          {
            'id': 'call_1',
            'name': 'lookupLocalDraft',
            'result': {'email': 'a@b.com'},
          },
        ],
      );

      expect(req.isResume, true);
      expect(req.audioBytes, isNull);
      expect(req.fileName, isNull);
      expect(req.endpoint, isNull);
      expect(req.jsonBody, {
        'continuationId': 'cont-1',
        'results': [
          {
            'id': 'call_1',
            'name': 'lookupLocalDraft',
            'result': {'email': 'a@b.com'},
          },
        ],
      });
    });
  });
}
