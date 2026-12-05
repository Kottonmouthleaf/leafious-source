#!/usr/bin/env bash
# iPhone/iPad build - needs a Mac with Xcode (Apple's rule, not ours).
# Run:  bash tool/setup.sh   then open ios/Runner.xcworkspace in Xcode, pick your iPhone, press Run.
set -euo pipefail
cd "$(dirname "$0")/.."
command -v flutter >/dev/null || { echo "Install Flutter first: https://docs.flutter.dev/get-started/install/macos"; exit 1; }
[ -f ios/Runner/AppDelegate.swift ] || flutter create --platforms=windows,android,ios --org com.fourleaf --project-name leafious .
rm -f test/widget_test.dart
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName Leafious" ios/Runner/Info.plist 2>/dev/null || true
flutter pub get
flutter build ios --release --no-codesign
echo "Done. Open ios/Runner.xcworkspace in Xcode to install on your iPhone or upload to the App Store."
