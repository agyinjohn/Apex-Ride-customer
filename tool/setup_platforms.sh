#!/usr/bin/env bash
# Generates the android/ and ios/ folders and adds the permissions and Google Maps key
# this app needs. Run once after cloning:  bash tool/setup_platforms.sh YOUR_MAPS_API_KEY
set -euo pipefail

KEY="${1:-YOUR_GOOGLE_MAPS_API_KEY}"
ORG="com.apexride"

if [ ! -d android ] || [ ! -d ios ]; then
  flutter create . --org "$ORG" --platforms android,ios --project-name "$(grep '^name:' pubspec.yaml | awk '{print $2}')"
fi

MANIFEST=android/app/src/main/AndroidManifest.xml
if ! grep -q "com.google.android.geo.API_KEY" "$MANIFEST"; then
  # Permissions before <application>, Maps key inside it.
  perl -0pi -e 's#<application#<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\n    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n    <application#' "$MANIFEST"
  perl -0pi -e "s#(<application[^>]*>)#\$1\n        <meta-data android:name=\"com.google.android.geo.API_KEY\" android:value=\"$KEY\"/>#" "$MANIFEST"
  # Allow plain HTTP to a local development API.
  perl -0pi -e 's#<application#<application android:usesCleartextTraffic="true"#' "$MANIFEST"
fi

# Push: notification channels, created at start-up, and the default for messages without one.
if ! grep -q default_notification_channel_id "$MANIFEST"; then
  perl -0pi -e 's#(<application[^>]*>)#$1\n        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="trips"/>#' "$MANIFEST"
  perl -0pi -e 's#(<uses-permission android:name="android.permission.INTERNET"/>)#$1\n    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>#' "$MANIFEST"
fi
ACTIVITY=$(find android/app/src/main -name MainActivity.kt | head -1)
if [ -n "$ACTIVITY" ] && ! grep -q createNotificationChannel "$ACTIVITY"; then
  perl -0pi -e 's#class MainActivity\s*:\s*FlutterActivity\(\)\s*(\{\s*\})?#class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        if (android.os.Build.VERSION.SDK_INT >= 26) {
            val nm = getSystemService(android.app.NotificationManager::class.java)
            nm.createNotificationChannel(android.app.NotificationChannel("trips", "Trip updates", android.app.NotificationManager.IMPORTANCE_HIGH))
            nm.createNotificationChannel(android.app.NotificationChannel("account", "Payments and account", android.app.NotificationManager.IMPORTANCE_DEFAULT))
        }
    }
}#' "$ACTIVITY"
fi

# Google Maps needs minSdk 21+; geolocator needs compileSdk 34+.
GRADLE=$(ls android/app/build.gradle* | head -1)
perl -pi -e 's/minSdk\s*=\s*flutter\.minSdkVersion/minSdk = 23/; s/minSdkVersion flutter\.minSdkVersion/minSdkVersion 23/' "$GRADLE"

PLIST=ios/Runner/Info.plist
if ! grep -q NSLocationWhenInUseUsageDescription "$PLIST"; then
  perl -0pi -e 's#<dict>#<dict>\n\t<key>NSLocationWhenInUseUsageDescription</key>\n\t<string>Apex Ride uses your location to set your pickup point.</string>#' "$PLIST"
fi

if ! grep -q remote-notification "$PLIST"; then
  # Lets a push wake the app; also enable Push Notifications in Xcode (Signing & Capabilities).
  perl -0pi -e 's#<dict>#<dict>\n\t<key>UIBackgroundModes</key>\n\t<array><string>remote-notification</string></array>#' "$PLIST"
fi

APPDELEGATE=ios/Runner/AppDelegate.swift
if ! grep -q GMSServices "$APPDELEGATE"; then
  perl -0pi -e 's#import UIKit#import UIKit\nimport GoogleMaps#; s#(GeneratedPluginRegistrant.register)#GMSServices.provideAPIKey("'"$KEY"'")\n    $1#' "$APPDELEGATE"
fi

flutter pub get
echo "Done. Run: flutter run --dart-define=API_URL=http://<your-computer-ip>:3000"
echo "For push notifications add the FIREBASE_* --dart-define values (see README)."
