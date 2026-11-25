// tool/configure_android.dart
//
// Run ONCE after `flutter create`:   dart run tool/configure_android.dart
//
// Adds what Zaffa needs to the generated android/ folder:
//  * permissions: internet, location (GPS), camera (QR + photos), notifications
//  * app name "Zaffa" and the default push-notification channel
//  * core library desugaring (needed by flutter_local_notifications)
//  * kotlin.incremental=false (avoids a Windows build error when the project
//    and the pub cache are on different drives)
// Safe to run more than once.
import 'dart:io';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml');
  final gradle = File('android/app/build.gradle.kts');
  final props = File('android/gradle.properties');

  if (!manifest.existsSync() || !gradle.existsSync()) {
    stderr.writeln('android/ not found. Run `flutter create . --platforms android` first.');
    exit(1);
  }

  // ------------------------------------------------------------ manifest
  var m = manifest.readAsStringSync();
  const perms = [
    'android.permission.INTERNET',
    'android.permission.ACCESS_FINE_LOCATION',
    'android.permission.ACCESS_COARSE_LOCATION',
    'android.permission.CAMERA',
    'android.permission.POST_NOTIFICATIONS',
  ];
  final missing = perms.where((p) => !m.contains('"$p"')).toList();
  if (missing.isNotEmpty) {
    final lines = missing.map((p) => '    <uses-permission android:name="$p"/>').join('\n');
    m = m.replaceFirstMapped(RegExp(r'<manifest[^>]*>'), (x) => '${x[0]}\n$lines');
  }
  m = m.replaceFirst(RegExp(r'android:label="[^"]*"'), 'android:label="Zaffa"');
  const channelMeta = 'com.google.firebase.messaging.default_notification_channel_id';
  if (!m.contains(channelMeta)) {
    m = m.replaceFirst(
      '</application>',
      '    <meta-data\n'
          '            android:name="$channelMeta"\n'
          '            android:value="zaffa_bookings" />\n'
          '    </application>',
    );
  }
  manifest.writeAsStringSync(m);
  stdout.writeln('✓ AndroidManifest.xml');

  // -------------------------------------------------------------- gradle
  var g = gradle.readAsStringSync();
  if (!g.contains('isCoreLibraryDesugaringEnabled')) {
    g = g.replaceFirst(
      RegExp(r'compileOptions\s*\{'),
      'compileOptions {\n        isCoreLibraryDesugaringEnabled = true',
    );
  }
  if (!g.contains('desugar_jdk_libs')) {
    g = '${g.trimRight()}\n\ndependencies {\n'
        '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
        '}\n';
  }
  gradle.writeAsStringSync(g);
  stdout.writeln('✓ app/build.gradle.kts');

  // ---------------------------------------------------- gradle.properties
  var p = props.existsSync() ? props.readAsStringSync() : '';
  if (!p.contains('kotlin.incremental')) {
    p = '${p.trimRight()}\nkotlin.incremental=false\n';
    props.writeAsStringSync(p);
  }
  stdout.writeln('✓ gradle.properties');
  stdout.writeln('Android is ready for Zaffa.');
}
