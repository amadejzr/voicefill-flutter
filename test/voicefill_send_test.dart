import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:voicefill/src/voicefill_client.dart';
import 'package:voicefill/src/voicefill_recorder.dart';
import 'package:voicefill/src/voicefill_recording.dart';
import 'package:voicefill/src/voicefill_request.dart';
import 'package:voicefill/src/voicefill_result.dart';
import 'package:voicefill/src/voicefill_exception.dart';

class MockVoiceFillRecorder extends Mock implements VoiceFillRecorder {}

void main() {
  late MockVoiceFillRecorder mockRecorder;
  late String storage;

  setUp(() {
    mockRecorder = MockVoiceFillRecorder();
    when(() => mockRecorder.dispose()).thenAnswer((_) async {});
    storage =
        '${Directory.systemTemp.path}/vf_send_${DateTime.now().microsecondsSinceEpoch}';
    Directory(storage).createSync(recursive: true);
  });

  tearDown(() {
    final dir = Directory(storage);
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<VoiceFillRecording> writeRecording(String name, List<int> bytes) async {
    final path = '$storage/$name';
    await File(path).writeAsBytes(bytes);
    return VoiceFillRecording(path: path);
  }

  VoiceFill build({VoiceFillSender? sender}) => VoiceFill.withRecorder(
        recorder: mockRecorder,
        storagePath: storage,
        sender: sender,
      );

  group('send', () {
    test('returns typed result and marks recording processed on completed',
        () async {
      final captured = <VoiceFillRequest>[];
      final vf = build(sender: (req) async {
        captured.add(req);
        return {
          'status': 'completed',
          'data': {'food': 'pizza'},
          'transcript': 'I want pizza',
        };
      });
      final rec = await writeRecording('rec.m4a', [1, 2, 3]);

      final result = await vf.send<Map<String, dynamic>>(rec, decode: (m) => m);

      expect(result.data, {'food': 'pizza'});
      expect(result.transcript, 'I want pizza');
      expect(File(rec.path).existsSync(), false);

      expect(captured.single.isResume, false);
      expect(captured.single.fileName, 'rec.m4a');
      expect(captured.single.mimeType, 'audio/mp4');
      expect(captured.single.fileFieldName, 'audio');
      expect(captured.single.audioBytes, [1, 2, 3]);
      await vf.dispose();
    });

    test('sends requested tools, language and context as fields', () async {
      final captured = <VoiceFillRequest>[];
      final vf = build(sender: (req) async {
        captured.add(req);
        return {'status': 'completed', 'data': {}};
      });
      final rec = await writeRecording('rec.m4a', [1]);

      await vf.send<Map<String, dynamic>>(
        rec,
        decode: (m) => m,
        tools: ['searchContacts'],
        language: 'sl',
        context: {'savedProfile': {'name': 'John'}},
      );

      expect(captured.single.fields['tools'], 'searchContacts');
      expect(captured.single.fields['language'], 'sl');
      expect(
        jsonDecode(captured.single.fields['context']!),
        {'savedProfile': {'name': 'John'}},
      );
      await vf.dispose();
    });

    test('defaults requested tools to registered client-tool names', () async {
      final captured = <VoiceFillRequest>[];
      final vf = build(sender: (req) async {
        captured.add(req);
        return {'status': 'completed', 'data': {}};
      });
      vf.onClientTool('searchLocalContacts', (args) async => []);
      vf.onClientTool('lookupLocalDraft', (args) async => {});
      final rec = await writeRecording('rec.m4a', [1]);

      await vf.send<Map<String, dynamic>>(rec, decode: (m) => m);

      final sent = captured.single.fields['tools']!.split(',');
      expect(sent, containsAll(['searchLocalContacts', 'lookupLocalDraft']));
      await vf.dispose();
    });

    test('omits the tools field when none are requested or registered',
        () async {
      final captured = <VoiceFillRequest>[];
      final vf = build(sender: (req) async {
        captured.add(req);
        return {'status': 'completed', 'data': {}};
      });
      final rec = await writeRecording('rec.m4a', [1]);

      await vf.send<Map<String, dynamic>>(rec, decode: (m) => m);

      expect(captured.single.fields.containsKey('tools'), false);
      await vf.dispose();
    });

    test('passes the endpoint into the request', () async {
      final captured = <VoiceFillRequest>[];
      final vf = build(sender: (req) async {
        captured.add(req);
        return {'status': 'completed', 'data': {}};
      });
      final rec = await writeRecording('rec.m4a', [1]);

      await vf.send<Map<String, dynamic>>(
        rec,
        decode: (m) => m,
        endpoint: 'https://api.example.com/odstrel',
      );

      expect(captured.single.endpoint, 'https://api.example.com/odstrel');
      await vf.dispose();
    });

    test('treats a reply with no status but a data object as completed',
        () async {
      final vf = build(sender: (req) async {
        return {
          'data': {'food': 'pizza'},
          'transcript': 'pizza please',
        };
      });
      final rec = await writeRecording('rec.m4a', [1]);

      final result = await vf.send<Map<String, dynamic>>(rec, decode: (m) => m);

      expect(result.data, {'food': 'pizza'});
      expect(result.transcript, 'pizza please');
      expect(File(rec.path).existsSync(), false);
      await vf.dispose();
    });

    test('runs the client-tools round-trip and resumes', () async {
      final captured = <VoiceFillRequest>[];
      Map<String, dynamic>? handlerArgs;
      final vf = build(sender: (req) async {
        captured.add(req);
        if (!req.isResume) {
          return {
            'status': 'needs_client_tools',
            'continuationId': 'k1',
            'transcript': 'schedule with jane',
            'calls': [
              {
                'id': 'c1',
                'name': 'lookupLocalDraft',
                'args': {'contactName': 'Jane'},
              },
            ],
          };
        }
        return {
          'status': 'completed',
          'data': {'attendee': 'Jane'},
        };
      });
      vf.onClientTool('lookupLocalDraft', (args) async {
        handlerArgs = args;
        return {'email': 'jane@local.com'};
      });
      final rec = await writeRecording('rec.m4a', [9]);

      final result = await vf.send<Map<String, dynamic>>(rec, decode: (m) => m);

      expect(handlerArgs, {'contactName': 'Jane'});
      expect(result.data, {'attendee': 'Jane'});
      expect(result.transcript, 'schedule with jane');

      final resume = captured[1];
      expect(resume.isResume, true);
      expect(resume.jsonBody, {
        'continuationId': 'k1',
        'results': [
          {
            'id': 'c1',
            'name': 'lookupLocalDraft',
            'result': {'email': 'jane@local.com'},
          },
        ],
      });
      expect(File(rec.path).existsSync(), false);
      await vf.dispose();
    });

    test('throws ClientToolException for an unregistered requested tool and '
        'leaves the recording pending', () async {
      final vf = build(sender: (req) async {
        return {
          'status': 'needs_client_tools',
          'continuationId': 'k1',
          'calls': [
            {'id': 'c1', 'name': 'unknownTool', 'args': {}},
          ],
        };
      });
      final rec = await writeRecording('rec.m4a', [1]);

      await expectLater(
        vf.send<Map<String, dynamic>>(rec, decode: (m) => m),
        throwsA(isA<ClientToolException>()),
      );
      expect(File(rec.path).existsSync(), true);
      await vf.dispose();
    });

    test('throws SendException after exceeding maxRounds', () async {
      final vf = build(sender: (req) async {
        return {
          'status': 'needs_client_tools',
          'continuationId': 'k',
          'calls': [
            {'id': 'c1', 'name': 'loop', 'args': {}},
          ],
        };
      });
      vf.onClientTool('loop', (args) async => 'again');
      final rec = await writeRecording('rec.m4a', [1]);

      await expectLater(
        vf.send<Map<String, dynamic>>(rec, decode: (m) => m, maxRounds: 2),
        throwsA(isA<SendException>()),
      );
      await vf.dispose();
    });

    test('throws SendException on an unrecognized status', () async {
      final vf = build(sender: (req) async => {'status': 'weird'});
      final rec = await writeRecording('rec.m4a', [1]);

      await expectLater(
        vf.send<Map<String, dynamic>>(rec, decode: (m) => m),
        throwsA(isA<SendException>()),
      );
      await vf.dispose();
    });

    test('throws SendException when no sender is configured', () async {
      final vf = build();
      final rec = await writeRecording('rec.m4a', [1]);

      await expectLater(
        vf.send<Map<String, dynamic>>(rec, decode: (m) => m),
        throwsA(isA<SendException>()),
      );
      await vf.dispose();
    });

    test('wraps a throwing sender in SendException and leaves recording pending',
        () async {
      final vf = build(sender: (req) async => throw Exception('socket closed'));
      final rec = await writeRecording('rec.m4a', [1]);

      await expectLater(
        vf.send<Map<String, dynamic>>(rec, decode: (m) => m),
        throwsA(isA<SendException>()),
      );
      expect(File(rec.path).existsSync(), true);
      await vf.dispose();
    });
  });

  group('developer-composed flush', () {
    test('looping pendingRecordings + send flushes the queue, leaving failures',
        () async {
      // The sender branches on the file name carried by the request.
      final vf = build(sender: (req) async {
        if (req.fileName!.startsWith('fail')) throw Exception('boom');
        return {'status': 'completed', 'data': {'ok': true}};
      });
      final ok = await writeRecording('ok.m4a', [1]);
      final bad = await writeRecording('fail.m4a', [2]);

      final results = <VoiceFillResult<Map<String, dynamic>>>[];
      for (final rec in await vf.pendingRecordings()) {
        try {
          results.add(await vf.send<Map<String, dynamic>>(rec, decode: (m) => m));
        } on VoiceFillException {
          // developer's policy: leave it queued and move on
        }
      }

      expect(results.length, 1);
      expect(results.single.data, {'ok': true});
      expect(File(ok.path).existsSync(), false);
      expect(File(bad.path).existsSync(), true);
      await vf.dispose();
    });
  });
}
