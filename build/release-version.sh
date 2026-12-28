#!/usr/bin/env bash
# Bumps the shared version, updates CHANGELOG.md, and commits and tags the result (locally; nothing is pushed).
#
#   build/release-version.sh prerelease          the next preview: 0.3.0-preview.1, 0.3.0-preview.2, ...
#   build/release-version.sh stable              the next release: 0.3.0
#   build/release-version.sh stable 0.4.0        that version (also for a preview: prerelease 0.4.0-preview.1)
#
# The next version comes from the conventional commits since the last release tag.
set -euo pipefail
cd "$(dirname "$0")/.."

channel=${1:?usage: release-version.sh <prerelease|stable> [version]}
version=${2:-}

case $channel in
  prerelease) options=(--pre-release preview) ;;
  stable) options=(--aggregate-pre-releases) ;;
  *) echo "Unknown channel '$channel': use prerelease or stable." >&2; exit 1 ;;
esac

# Versionize reads the current version from Directory.Build.props. If the last release's version commit is not here yet, the
# next version would be worked out from the wrong place.
current=$(sed -n 's/.*<Version>\(.*\)<\/Version>.*/\1/p' Directory.Build.props)
latest=$(git -c versionsort.suffix=- tag --list 'v[0-9]*' --sort=-v:refname | head -n 1)
if [[ "v$current" != "$latest" ]]; then
  echo "Directory.Build.props is at $current, but the latest release tag is $latest. Merge the pull request of that release first." >&2
  exit 1
fi

dotnet tool restore >&2
if [[ -z $version ]]; then
  preview=$(dotnet versionize --dry-run "${options[@]}")
  version=$(sed -n 's/.*bumping version from [^ ]* to \([^ ]*\) .*/\1/p' <<< "$preview" | tr -d '\r' | head -n 1)
  if [[ -z $version ]]; then echo "$preview" >&2; echo "Versionize found nothing to release." >&2; exit 1; fi
  # Versionize numbers previews from 0; Ion's start at 1.
  if [[ $version == *-preview.0 ]]; then version=${version%.0}.1; fi
fi

if [[ $channel == prerelease && $version != *-* ]] || [[ $channel == stable && $version == *-* ]]; then
  echo "$version is not a $channel version." >&2
  exit 1
fi

# --release-as sets the version, so only the changelog option still applies.
[[ $channel == stable ]] || options=()
dotnet versionize --release-as "$version" "${options[@]}" >&2
git rev-parse --verify --quiet "refs/tags/v$version" > /dev/null || { echo "Versionize did not create the tag v$version." >&2; exit 1; }
echo "$version"
