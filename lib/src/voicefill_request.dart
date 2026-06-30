import 'dart:typed_data';

/// Builds the network request the host app must deliver, then returns the
/// backend's decoded JSON reply.
///
/// The package never imports an HTTP client — the developer supplies a sender
/// backed by their own `dio`/`http` instance, owning the URL, headers, and
/// transport. The sender branches on [VoiceFillRequest.isResume] to pick its
/// endpoint and body.
typedef VoiceFillSender = Future<Map<String, dynamic>> Function(
  VoiceFillRequest request,
);

/// A transport-agnostic description of one call to the backend.
///
/// Two shapes, one type:
/// - [VoiceFillRequest.fill] — a `multipart/form-data` audio upload.
/// - [VoiceFillRequest.resume] — a JSON body resuming a paused extraction with
///   the device's client-tool results.
class VoiceFillRequest {
  /// `false` for an audio upload, `true` for a client-tool resume.
  final bool isResume;

  /// Raw audio bytes for an upload. `null` on a resume.
  final Uint8List? audioBytes;

  /// File name (with extension) for an upload. `null` on a resume.
  final String? fileName;

  /// MIME type for an upload. `null` on a resume.
  final String? mimeType;

  /// Multipart field name the audio is sent under. Defaults to `audio`.
  final String fileFieldName;

  /// Extra multipart text fields (e.g. `tools`, `language`, `context`).
  final Map<String, String> fields;

  /// JSON body for a resume request. `null` on an upload.
  final Map<String, dynamic>? jsonBody;

  /// An opaque routing hint the caller passes through to its sender — typically
  /// the target URL or a logical route the sender maps to one. `null` if the
  /// sender already knows where to send.
  final String? endpoint;

  const VoiceFillRequest._({
    required this.isResume,
    this.audioBytes,
    this.fileName,
    this.mimeType,
    this.fileFieldName = 'audio',
    this.fields = const {},
    this.jsonBody,
    this.endpoint,
  });

  /// An audio upload carrying [audioBytes] plus optional text [fields].
  factory VoiceFillRequest.fill({
    required Uint8List audioBytes,
    required String fileName,
    required String mimeType,
    String fileFieldName = 'audio',
    Map<String, String> fields = const {},
    String? endpoint,
  }) {
    return VoiceFillRequest._(
      isResume: false,
      audioBytes: audioBytes,
      fileName: fileName,
      mimeType: mimeType,
      fileFieldName: fileFieldName,
      fields: fields,
      endpoint: endpoint,
    );
  }

  /// A resume of the paused extraction [continuationId] with the device's
  /// client-tool [results] (`[{ id, name, result }]`).
  factory VoiceFillRequest.resume({
    required String continuationId,
    required List<Map<String, dynamic>> results,
    String? endpoint,
  }) {
    return VoiceFillRequest._(
      isResume: true,
      jsonBody: {
        'continuationId': continuationId,
        'results': results,
      },
      endpoint: endpoint,
    );
  }
}
