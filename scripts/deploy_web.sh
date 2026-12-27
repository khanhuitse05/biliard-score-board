#!/usr/bin/env bash
# Builds the web app on this machine and pushes it to the gh-pages branch, for
# GitHub Pages. Stand-in for .github/workflows/deploy.yml while GitHub Actions
# is disabled.
#
#   scripts/deploy_web.sh              test, build and push
#   scripts/deploy_web.sh --build-only test and build, push nothing
set -euo pipefail

domain=score.khanhto.dev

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
  echo "Built build/web, nothing pushed."
  exit 0
fi

# Serve the files as they are, on the custom domain.
rm -f build/web/.last_build_id
touch build/web/.nojekyll
echo "$domain" > build/web/CNAME

# Commit build/web on top of gh-pages without touching the checkout.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GIT_INDEX_FILE="$tmp/index"
git --work-tree=build/web add --all --force
tree=$(git write-tree)

parent=()
if [[ -n $(git ls-remote origin refs/heads/gh-pages) ]]; then
  git fetch --quiet origin gh-pages
  parent=(-p "$(git rev-parse FETCH_HEAD)")
fi
commit=$(git commit-tree "$tree" ${parent[@]+"${parent[@]}"} \
  -m "deploy: $(git rev-parse --short HEAD)")

git push origin "$commit:refs/heads/gh-pages"
