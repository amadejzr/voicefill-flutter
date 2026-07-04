# voicefill

Voice-driven form filling for Flutter. Record audio, manage files, and parse structured responses from your backend.

This is the client-side companion to [`@voicefill/core`](https://github.com/amadejzr/voicefill-core) (the Node.js backend library). The package owns recording, durable offline storage, and the extraction round-trip. It **never imports an HTTP client** — you inject the transport, so the URL, headers, and auth stay entirely yours.

## Install

```yaml
dependencies:
  voicefill: ^0.1.0
```

## Quick Start

```dart
import 'package:voicefill/voicefill.dart';
import 'package:dio/dio.dart'; // your HTTP client — the package never ships one

final dio = Dio();

// 1. Create the client, injecting your transport. URL, headers, and auth are yours.
final voiceFill = VoiceFill(
  sender: (request) async {
    if (request.isResume) {
      final res = await dio.post(
        'https://api.example.com/resume',
        data: request.jsonBody,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return (res.data as Map).cast<String, dynamic>();
    }
    final res = await dio.post(
      'https://api.example.com/fill',
      data: FormData.fromMap({
        request.fileFieldName: MultipartFile.fromBytes(
          request.audioBytes!,
          filename: request.fileName,
          contentType: DioMediaType.parse(request.mimeType!),
        ),
        ...request.fields, // tools, language, context
      }),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    return (res.data as Map).cast<String, dynamic>();
  },
);

// 2. Record — durably stored offline, survives app restarts.
await voiceFill.startRecording();
// ... user talks ...
final recording = await voiceFill.stopRecording();

// 3. Send when you choose. The SDK drives transcription + structured extraction,
//    marks the recording processed on success, and leaves it queued on failure.
final result = await voiceFill.send<Contact>(recording, decode: Contact.fromJson);

print(result.data);       // Contact instance
print(result.transcript); // "Hi, my name is John Doe..."
```

## API

### `VoiceFill`

Main class — handles recording and file management.

```dart
// Default storage (app support directory)
final voiceFill = VoiceFill();

// Pick a base location: applicationSupport (default), documents, or temporary
final voiceFill = VoiceFill(storageLocation: StorageLocation.documents);

// Custom storage path (takes precedence over storageLocation)
final voiceFill = VoiceFill(storagePath: '/path/to/recordings');
```

#### Recording

```dart
// Check microphone permission
final granted = await voiceFill.hasPermission();

// Start recording (AAC/m4a format)
await voiceFill.startRecording();

// Or write to an exact path you control (e.g. group by order/session).
// Custom-path recordings live outside the managed queue — you own cleanup.
await voiceFill.startRecording(path: '/your/dir/order-7.m4a');

// Check state
voiceFill.isRecording;  // bool
voiceFill.state;        // RecordingState.idle | RecordingState.recording

// Listen to state changes
voiceFill.stateStream.listen((state) {
  print('Recording state: $state');
});

// Stop and get the recording
final recording = await voiceFill.stopRecording();
```

#### File Management

```dart
// List all recordings in the managed queue (recurses sub-folders)
final recordings = await voiceFill.listRecordings();

// Only the ones still waiting to be sent
final pending = await voiceFill.pendingRecordings();

// Size + count of the offline queue
final info = await voiceFill.storageInfo();

// Delete every managed recording (leaves other files/dirs untouched)
await voiceFill.clearRecordings();

// Clean up when done
voiceFill.dispose();
```

#### Sending & offline sync

The package **never imports an HTTP client.** You inject a `VoiceFillSender` — a
function that carries one request over *your* transport (base URL, headers, auth,
socket-level retries) and returns the backend's decoded JSON. The SDK owns
recording, durable storage, and the extraction round-trip; you own the network.

A request comes in one of two shapes — branch on `request.isResume`:

- **Upload** (`isResume == false`) — `multipart/form-data`: put `request.audioBytes`
  under `request.fileFieldName`, and spread `request.fields` (tools, language, context).
- **Resume** (`isResume == true`) — a JSON body in `request.jsonBody`, returning the
  device's client-tool results to a paused extraction.

```dart
// Send one recording when you choose. On success it leaves the queue;
// on failure it stays queued so you can retry it later.
final result = await voiceFill.send<Contact>(recording, decode: Contact.fromJson);
```

There is deliberately **no built-in `sync()`**. Flushing the backlog is policy —
ordering, concurrency, retry, backoff, which recordings to send — and that's
yours to own. Compose it from the two primitives:

```dart
for (final rec in await voiceFill.pendingRecordings()) {
  try {
    await voiceFill.send<Contact>(rec, decode: Contact.fromJson);
  } on VoiceFillException {
    // your policy: retry, back off, stop, log — whatever fits your app
  }
}
```

On-device **client tools** let the backend ask the device to look something up
mid-extraction (a local contact, a saved draft). Register handlers by name:

```dart
voiceFill.onClientTool('lookupLocalContact', (args) async {
  return await myContacts.find(args['name']);
});
```

### `VoiceFillRecording`

Represents a recorded audio file.

```dart
recording.path;              // '/path/to/recording_2026-05-13T12-30-45.m4a'
recording.fileName;          // 'recording_2026-05-13T12-30-45.m4a'
recording.mimeType;          // 'audio/mp4'
recording.exists;            // bool

await recording.readAsBytes(); // Uint8List — for building multipart requests
await recording.delete();      // Remove the file
```

### `VoiceFillResult<T>`

Parses the structured response from your backend.

```dart
final result = VoiceFillResult<Contact>.fromJson(
  responseJson,
  fromJson: Contact.fromJson,
);

result.data;       // your typed model
result.transcript; // raw transcript text
```

Expected JSON shape (matches `@voicefill/core` output):

```json
{
  "data": { "firstName": "John", "lastName": "Doe", "email": "john@example.com" },
  "transcript": "Hi, my name is John Doe..."
}
```

## Platform Setup

### Android

**1. Set minimum SDK version** in `android/app/build.gradle`:

```gradle
android {
    defaultConfig {
        minSdk = 23
    }
}
```

**2. Add microphone permission** in `android/app/src/main/AndroidManifest.xml`:

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.RECORD_AUDIO" />

    <!-- Optional: if you want bluetooth headset/earbuds support -->
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />

    <application ...>
```

### iOS

**1. Add microphone usage description** in `ios/Runner/Info.plist`:

```xml
<dict>
    <key>NSMicrophoneUsageDescription</key>
    <string>We need microphone access to fill forms with your voice.</string>
    ...
</dict>
```

**2. Set minimum deployment target** to iOS 11.0 or higher in `ios/Podfile`:

```ruby
platform :ios, '11.0'
```

### Permissions at Runtime

The first call to `startRecording()` triggers the OS microphone permission dialog. You can check ahead of time with `hasPermission()`. If permission is denied, a `PermissionException` is thrown.

```dart
if (!await voiceFill.hasPermission()) {
  // Show your own UI explaining why you need the mic
}

try {
  await voiceFill.startRecording();
} on PermissionException {
  // User denied microphone access
}
```

## Error Handling

```dart
import 'package:voicefill/voicefill.dart';

try {
  await voiceFill.startRecording();
} on PermissionException catch (e) {
  // Microphone permission not granted
} on RecordingException catch (e) {
  // Already recording, or recording failed
} on VoiceFillException catch (e) {
  // Base exception — catches all voicefill errors
}
```

## Storage

Recordings are saved as `.m4a` files (AAC-LC codec). By default, they go to the app's support directory under a `voicefill/` subfolder.

Choose a different base location, or override with a fully custom path:

```dart
// applicationSupport (default), documents, or temporary
final voiceFill = VoiceFill(storageLocation: StorageLocation.documents);

// Fully custom path (wins over storageLocation)
final voiceFill = VoiceFill(storagePath: '/path/to/my/recordings');
```

Files are named with timestamps: `recording_2026-05-13T12-30-45-123456.m4a`

## Platforms

- iOS
- Android

## License

MIT
