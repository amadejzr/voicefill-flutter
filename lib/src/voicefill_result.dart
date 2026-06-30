class VoiceFillResult<T> {
  final T data;
  final String transcript;

  const VoiceFillResult({required this.data, required this.transcript});

  factory VoiceFillResult.fromJson(
    Map<String, dynamic> json, {
    required T Function(Map<String, dynamic>) fromJson,
  }) {
    return VoiceFillResult(
      data: fromJson(json['data'] as Map<String, dynamic>),
      transcript: json['transcript'] as String? ?? '',
    );
  }
}
