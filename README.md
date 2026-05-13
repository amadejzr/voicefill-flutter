# voicefill

Voice-driven form filling for Flutter. Record audio, manage files, and parse structured responses from your backend.

This is the client-side companion to [`@voicefill/core`](https://github.com/amadejzr/voicefill-core) (the Node.js backend library). The package handles recording and file management — you bring your own HTTP client.

## Install

```yaml
dependencies:
  voicefill: ^0.1.0
```

## Quick Start

```dart
import 'package:voicefill/voicefill.dart';
import 'package:dio/dio.dart';

// 1. Create client
final voiceFill = VoiceFill();

// 2. Record audio
await voiceFill.startRecording();
// ... user talks ...
final recording = await voiceFill.stopRecording();

// 3. Send with your HTTP client (dio, http, etc.)
final response = await Dio().post(
  'https://api.example.com/fill',
  data: FormData.fromMap({
    'audio': await MultipartFile.fromFile(
      recording.path,
      filename: recording.fileName,
      contentType: DioMediaType.parse(recording.mimeType),
    ),
    'language': 'en',
  }),
);

// 4. Parse the response
final result = VoiceFillResult<Contact>.fromJson(
  response.data,
  fromJson: Contact.fromJson,
);

print(result.data);       // Contact instance
print(result.transcript); // "Hi, my name is John Doe..."
```

## API

### `VoiceFill`

Main class — handles recording and file management.

```dart
// Default storage (app temp directory)
final voiceFill = VoiceFill();

// Custom storage path
final voiceFill = VoiceFill(storagePath: '/path/to/recordings');
```

#### Recording

```dart
// Check microphone permission
final granted = await voiceFill.hasPermission();

// Start recording (AAC/m4a format)
await voiceFill.startRecording();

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
// List all recordings in storage
final recordings = await voiceFill.listRecordings();

// Delete all recordings
await voiceFill.clearRecordings();

// Clean up when done
voiceFill.dispose();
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

Recordings are saved as `.m4a` files (AAC-LC codec). By default, they go to the app's temporary directory under a `voicefill/` subfolder.

Override with a custom path:

```dart
final voiceFill = VoiceFill(storagePath: '/path/to/my/recordings');
```

Files are named with timestamps: `recording_2026-05-13T12-30-45-123456.m4a`

## Platforms

- iOS
- Android

## License

MIT
