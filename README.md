# Low-Size Flutter Voice Recorder

This directory contains the essential files to build a minimalistic and low-size Flutter voice recording application.

## Prerequisites
Since Flutter is not installed on this system, you need to copy these files to a system that has Flutter installed, or install Flutter here first.

## Instructions to Run / Build

1. **Create a new Flutter project** (on a machine with Flutter installed):
   ```bash
   flutter create my_voice_recorder
   cd my_voice_recorder
   ```

2. **Replace the generated files** with the ones provided here:
   - Copy `pubspec.yaml` into the root of `my_voice_recorder`.
   - Copy `lib/main.dart` into `my_voice_recorder/lib/main.dart` (replacing the default).

3. **Configure Android Permissions**:
   Open `android/app/src/main/AndroidManifest.xml` in your new project and add the following permission right above the `<application>` tag:
   ```xml
   <uses-permission android:name="android.permission.RECORD_AUDIO" />
   ```

4. **Install Dependencies**:
   Run the following command in the terminal at the root of the project:
   ```bash
   flutter pub get
   ```

5. **Run or Build the App**:
   To test it on an emulator or connected device:
   ```bash
   flutter run
   ```
   
   To build a low-size APK for release:
   ```bash
   flutter build apk --release
   ```
   
> **Note on App Size**: We used the `record` and `audioplayers` packages along with AAC-LC encoding to ensure both the app and the resulting audio files remain as small as possible. Use the `--release` flag when building to strip debug symbols, significantly reducing the APK size.
