import 'package:flutter_test/flutter_test.dart';
import 'package:voicefill/src/voicefill_exception.dart';

void main() {
  group('SendException', () {
    test('is a VoiceFillException carrying a cause', () {
      final cause = Exception('socket closed');
      final e = SendException('send failed', cause);

      expect(e, isA<VoiceFillException>());
      expect(e.message, 'send failed');
      expect(e.cause, cause);
      expect(e.toString(), contains('SendException'));
    });
  });

  group('ClientToolException', () {
    test('is a VoiceFillException carrying the tool name', () {
      const e = ClientToolException('no handler', toolName: 'lookupLocalDraft');

      expect(e, isA<VoiceFillException>());
      expect(e.toolName, 'lookupLocalDraft');
      expect(e.toString(), contains('lookupLocalDraft'));
    });
  });
}
