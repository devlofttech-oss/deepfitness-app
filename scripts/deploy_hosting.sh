#!/usr/bin/env bash
# Builds the admin dashboard and deploys it to Firebase Hosting together
# with the public legal pages from docs/, served under /legal/:
#
#   https://deepfitess-app.web.app/                  dashboard
#   https://deepfitess-app.web.app/legal/privacy-policy.html
#   https://deepfitess-app.web.app/legal/account-deletion.html
#
# `flutter build web` empties build/web, so the pages are copied in after
# every build; deploying a fresh build without this script drops them.
#
# Credentials: GOOGLE_APPLICATION_CREDENTIALS pointing at a service
# account file, or `npx firebase-tools login`.
#
#   bash scripts/deploy_hosting.sh            build, then deploy
#   bash scripts/deploy_hosting.sh --no-build deploy the existing build
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "${1:-}" != "--no-build" ]]; then
  flutter build web --release
fi

mkdir -p build/web/legal
cp docs/*.html docs/style.css build/web/legal/

npx firebase-tools deploy --only hosting --project deepfitess-app --non-interactive
