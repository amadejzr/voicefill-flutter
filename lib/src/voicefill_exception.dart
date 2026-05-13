class VoiceFillException implements Exception {
  final String message;
  final Object? cause;

  const VoiceFillException(this.message, [this.cause]);

  @override
  String toString() => 'VoiceFillException: $message';
}

class RecordingException extends VoiceFillException {
  const RecordingException(super.message, [super.cause]);

  @override
  String toString() => 'RecordingException: $message';
}

class PermissionException extends VoiceFillException {
  const PermissionException(super.message, [super.cause]);

  @override
  String toString() => 'PermissionException: $message';
}
