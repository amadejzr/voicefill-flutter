import 'voicefill_exception.dart';

/// Runs on the device when the model asks for a client tool by [name]. Receives
/// the model's arguments and returns whatever the backend should see as the
/// tool's result.
typedef ClientToolHandler = Future<Object?> Function(Map<String, dynamic> args);

/// The device's set of client-tool handlers — the on-device counterpart to the
/// backend's tool registry. The backend names a tool; this looks the name up,
/// runs the handler, and shapes the answer the resume request expects.
class ClientToolRegistry {
  final Map<String, ClientToolHandler> _handlers = {};

  void register(String name, ClientToolHandler handler) {
    _handlers[name] = handler;
  }

  List<String> get names => _handlers.keys.toList();

  /// Runs each backend [calls] entry (`{ id, name, args }`) through its handler
  /// and returns the matching results (`{ id, name, result }`), in order.
  ///
  /// Throws [ClientToolException] if a call names a tool with no registered
  /// handler, or if a handler throws — the backend requires every pending call
  /// to be answered, so failing loud is correct.
  Future<List<Map<String, dynamic>>> run(
    List<Map<String, dynamic>> calls,
  ) async {
    final results = <Map<String, dynamic>>[];
    for (final call in calls) {
      final name = call['name'] as String;
      final handler = _handlers[name];
      if (handler == null) {
        throw ClientToolException(
          'No handler registered for client tool "$name"',
          toolName: name,
        );
      }

      final args = (call['args'] as Map?)?.cast<String, dynamic>() ?? const {};
      Object? result;
      try {
        result = await handler(args);
      } catch (err) {
        throw ClientToolException(
          'Handler for client tool "$name" threw',
          toolName: name,
          cause: err,
        );
      }

      results.add({'id': call['id'], 'name': name, 'result': result});
    }
    return results;
  }
}
