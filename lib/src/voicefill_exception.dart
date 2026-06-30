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

class SendException extends VoiceFillException {
  const SendException(super.message, [super.cause]);

  @override
  String toString() => 'SendException: $message';
}

class ClientToolException extends VoiceFillException {
  final String toolName;

  const ClientToolException(
    String message, {
    required this.toolName,
    Object? cause,
  }) : super(message, cause);

  @override
  String toString() => 'ClientToolException($toolName): $message';
}
