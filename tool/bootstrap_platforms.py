#!/usr/bin/env python3
"""Generates android/ and ios/ with `flutter create`, then applies the native
settings FitVoice needs. Safe to run again. Run from the project root."""
import pathlib
import re
import subprocess

subprocess.run(
    ["flutter", "create", "--org", "com.sajid", "--project-name", "fitvoice",
     "--platforms", "android,ios", "."],
    check=True,
)
# Template counter test; it refers to a MyApp class this project doesn't have.
pathlib.Path("test/widget_test.dart").unlink(missing_ok=True)

manifest = pathlib.Path("android/app/src/main/AndroidManifest.xml")
text = manifest.read_text()
for name in ("INTERNET", "ACCESS_NETWORK_STATE", "RECORD_AUDIO", "WAKE_LOCK",
             "POST_NOTIFICATIONS", "RECEIVE_BOOT_COMPLETED",
             "ACTIVITY_RECOGNITION", "ACCESS_FINE_LOCATION",
             "ACCESS_COARSE_LOCATION", "FOREGROUND_SERVICE",
             "FOREGROUND_SERVICE_LOCATION", "CAMERA"):
    line = f'    <uses-permission android:name="android.permission.{name}"/>\n'
    if line not in text:
        text = text.replace("    <application", line + "    <application", 1)
# Android 11+ hides speech services unless they are declared here.
if "android.speech.RecognitionService" not in text:
    text = text.replace(
        "<queries>",
        '<queries>\n'
        '        <intent><action android:name="android.speech.RecognitionService"/></intent>\n'
        '        <intent><action android:name="android.intent.action.TTS_SERVICE"/></intent>',
        1,
    )
text = text.replace('android:label="fitvoice"', 'android:label="FitVoice"')
# Reminders are scheduled by these, and set again after a restart.
if "ScheduledNotificationReceiver" not in text:
    text = text.replace(
        "    </application>",
        """        <receiver
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"
            android:exported="false"/>
        <receiver
            android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
            </intent-filter>
        </receiver>
        <meta-data
            android:name="com.google.firebase.messaging.default_notification_icon"
            android:resource="@drawable/ic_notification"/>
    </application>""", 1)
manifest.write_text(text)

for gradle in pathlib.Path("android/app").glob("build.gradle*"):
    source = gradle.read_text()
    source = re.sub(r"minSdk(Version)?\s*=?\s*flutter\.minSdkVersion",
                    "minSdk = maxOf(24, flutter.minSdkVersion)"
                    if gradle.suffix == ".kts" else "minSdk = 24", source)
    source = source.replace("compileSdk = flutter.compileSdkVersion",
                            "compileSdk = maxOf(37, flutter.compileSdkVersion)")
    # The notifications plugin needs newer Java classes on older phones.
    if gradle.suffix == ".kts" and "isCoreLibraryDesugaringEnabled" not in source:
        source = source.replace(
            "    compileOptions {",
            "    compileOptions {\n        isCoreLibraryDesugaringEnabled = true", 1)
        source += (
            "\ndependencies {\n"
            '    implementation("com.google.android.gms:play-services-fitness:21.2.0")\n'
            '    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n'
            "}\n")
    gradle.write_text(source)

plist = pathlib.Path("ios/Runner/Info.plist")
text = plist.read_text()
strings = {
    "NSMicrophoneUsageDescription":
        "FitVoice uses the microphone so you can control your workout by voice.",
    "NSSpeechRecognitionUsageDescription":
        "FitVoice turns spoken commands like pause and next into workout controls.",
}
for key, value in strings.items():
    if key not in text:
        text = text.replace(
            "</dict>\n</plist>",
            f"\t<key>{key}</key>\n\t<string>{value}</string>\n</dict>\n</plist>")
plist.write_text(text)
# After this script, tool/build_icons.py replaces the default Flutter icon.
print("Platform projects are ready.")
