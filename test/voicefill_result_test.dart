import 'package:flutter_test/flutter_test.dart';
import 'package:voicefill/src/voicefill_result.dart';

class Contact {
  final String name;
  final String email;

  Contact({required this.name, required this.email});

  factory Contact.fromJson(Map<String, dynamic> json) {
    return Contact(name: json['name'] as String, email: json['email'] as String);
  }
}

void main() {
  group('VoiceFillResult', () {
    test('fromJson parses data and transcript', () {
      final json = {
        'data': {'name': 'John', 'email': 'john@test.com'},
        'transcript': 'My name is John, email john@test.com',
      };

      final result = VoiceFillResult<Contact>.fromJson(
        json,
        fromJson: Contact.fromJson,
      );

      expect(result.data.name, 'John');
      expect(result.data.email, 'john@test.com');
      expect(result.transcript, 'My name is John, email john@test.com');
    });

    test('fromJson throws on missing data key', () {
      final json = {'transcript': 'hello'};

      expect(
        () => VoiceFillResult<Contact>.fromJson(json, fromJson: Contact.fromJson),
        throwsA(isA<TypeError>()),
      );
    });

    test('fromJson defaults transcript to empty when absent', () {
      final json = {
        'data': {'name': 'John', 'email': 'john@test.com'},
      };

      final result = VoiceFillResult<Contact>.fromJson(
        json,
        fromJson: Contact.fromJson,
      );

      expect(result.data.name, 'John');
      expect(result.transcript, '');
    });
  });
}
