#!/bin/sh

# Fail this script if any subcommand fails.
set -e

# The default execution directory of this script is the ci_scripts directory.
cd "$CI_PRIMARY_REPOSITORY_PATH" # change working directory to the root of your cloned repo.

# Install Flutter using git. Pinned to the same version as the Android CI
# (.github/workflows): an unpinned "stable" builds each release with whatever
# Flutter was current that day.
FLUTTER_VERSION=3.44.4
git clone https://github.com/flutter/flutter.git --depth 1 -b "$FLUTTER_VERSION" $HOME/flutter
export PATH="$PATH:$HOME/flutter/bin"

# This project's Xcode target isn't migrated to consume Flutter's Swift Package
# Manager integration (no FlutterGeneratedPluginSwiftPackage reference). When SPM
# is enabled, flutter pub get silently excludes any plugin that ships a
# Package.swift (connectivity_plus, device_info_plus, file_picker, etc.) from the
# CocoaPods install, and since Xcode has no SPM package to fall back on, those
# plugins' modules never get built ("Module 'X' not found"). Force CocoaPods for
# all plugins until the project is migrated to SPM.
flutter config --no-enable-swift-package-manager

# Install Flutter artifacts for iOS (--ios), or macOS (--macos) platforms.
flutter precache --ios

# Install Flutter dependencies.
flutter pub get

# Serveur visé par l'app. Le workflow Xcode Cloud des testeurs internes
# définit LOGISTISCOUT_API_ENV=dev : l'app vise le serveur de dev et propose
# le choix Dev/Prod à la connexion. Sans cette variable (testeurs externes,
# App Store), l'app vise la prod, sans choix.
# La valeur est normalisée (casse, espaces) : « Dev » ou « dev  » comptent.
API_ENV=$(printf '%s' "${LOGISTISCOUT_API_ENV:-}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
echo "Xcode Cloud : workflow='${CI_WORKFLOW:-?}' branche='${CI_BRANCH:-?}' LOGISTISCOUT_API_ENV='${LOGISTISCOUT_API_ENV:-<absente>}'"
if [ "$API_ENV" = "dev" ]; then
  echo "Build interne : serveur de dev par défaut, choix Dev/Prod activé"
  flutter build ios --config-only --release --no-codesign     --dart-define=API_BASE_URL=https://dev.logistiscout.fr
  # La build Xcode qui suit lit la cible dans Generated.xcconfig : on vérifie
  # qu'elle y est, sinon l'app partirait en prod sans le dire.
  if ! grep -q '^DART_DEFINES=' ios/Flutter/Generated.xcconfig; then
    echo "error: DART_DEFINES absent de ios/Flutter/Generated.xcconfig" >&2
    exit 1
  fi
  grep '^DART_DEFINES=' ios/Flutter/Generated.xcconfig
else
  echo "Build externe / App Store : serveur de prod uniquement"
fi

# Install CocoaPods using Homebrew.
HOMEBREW_NO_AUTO_UPDATE=1 # disable homebrew's automatic updates.
brew install cocoapods

# Install CocoaPods dependencies.
cd ios
pod repo update
pod install --repo-update

exit 0
