#!/usr/bin/env bash
# Builds the web app and uploads it to Cloudflare Pages from this machine.
# Stand-in for .github/workflows/deploy.yml while GitHub Actions is disabled.
#
#   scripts/deploy_web.sh              test, build and upload
#   scripts/deploy_web.sh --build-only test and build, upload nothing
set -euo pipefail

project=biliard-score-board
wrangler=(npx --yes wrangler@4)

case "${1:-}" in
  '' | --build-only) ;;
  *) echo "usage: $0 [--build-only]" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."

flutter pub get
flutter analyze
flutter test
flutter build web --release --base-href "/"
cp build/web/index.html build/web/404.html

if [[ "${1:-}" == --build-only ]]; then
  echo "Built build/web, nothing uploaded."
  exit 0
fi

"${wrangler[@]}" pages deploy build/web --project-name "$project" --branch main
