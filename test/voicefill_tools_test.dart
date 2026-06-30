import 'package:flutter_test/flutter_test.dart';
import 'package:voicefill/src/voicefill_tools.dart';
import 'package:voicefill/src/voicefill_exception.dart';

void main() {
  group('ClientToolRegistry', () {
    test('names lists registered handlers', () {
      final reg = ClientToolRegistry();
      reg.register('searchLocalContacts', (args) async => []);
      reg.register('lookupLocalDraft', (args) async => {});

      expect(reg.names, containsAll(['searchLocalContacts', 'lookupLocalDraft']));
    });

    test('run invokes handler with args and returns {id,name,result}', () async {
      final reg = ClientToolRegistry();
      Map<String, dynamic>? received;
      reg.register('lookupLocalDraft', (args) async {
        received = args;
        return {'email': 'jane@local.com'};
      });

      final results = await reg.run([
        {
          'id': 'call_1',
          'name': 'lookupLocalDraft',
          'args': {'contactName': 'Jane'},
        },
      ]);

      expect(received, {'contactName': 'Jane'});
      expect(results, [
        {
          'id': 'call_1',
          'name': 'lookupLocalDraft',
          'result': {'email': 'jane@local.com'},
        },
      ]);
    });

    test('run preserves order across multiple calls', () async {
      final reg = ClientToolRegistry();
      reg.register('a', (args) async => 1);
      reg.register('b', (args) async => 2);

      final results = await reg.run([
        {'id': 'c1', 'name': 'a', 'args': {}},
        {'id': 'c2', 'name': 'b', 'args': {}},
      ]);

      expect(results.map((r) => r['id']), ['c1', 'c2']);
      expect(results.map((r) => r['result']), [1, 2]);
    });

    test('run throws ClientToolException for an unregistered tool', () async {
      final reg = ClientToolRegistry();

      expect(
        () => reg.run([
          {'id': 'c1', 'name': 'unknown', 'args': {}},
        ]),
        throwsA(isA<ClientToolException>()
            .having((e) => e.toolName, 'toolName', 'unknown')),
      );
    });

    test('run wraps a throwing handler in ClientToolException', () async {
      final reg = ClientToolRegistry();
      reg.register('boom', (args) async => throw StateError('nope'));

      expect(
        () => reg.run([
          {'id': 'c1', 'name': 'boom', 'args': {}},
        ]),
        throwsA(isA<ClientToolException>()
            .having((e) => e.toolName, 'toolName', 'boom')),
      );
    });

    test('run treats missing args as an empty map', () async {
      final reg = ClientToolRegistry();
      Map<String, dynamic>? received;
      reg.register('noArgs', (args) async {
        received = args;
        return null;
      });

      await reg.run([
        {'id': 'c1', 'name': 'noArgs'},
      ]);

      expect(received, {});
    });
  });
}
