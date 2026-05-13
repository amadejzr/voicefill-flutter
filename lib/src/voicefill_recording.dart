import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;

class VoiceFillRecording {
  final String path;

  const VoiceFillRecording({required this.path});

  String get fileName => p.basename(path);

  String get mimeType => 'audio/mp4';

  bool get exists => File(path).existsSync();

  Future<Uint8List> readAsBytes() => File(path).readAsBytes();

  Future<void> delete() async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
