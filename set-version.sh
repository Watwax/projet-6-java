#!/usr/bin/env bash
#
# Écrit la version dans les fichiers du projet (Angular/npm ou Java/Gradle).
# Appelé par semantic-release (.releaserc.yml) au moment d'une release.
#
# Usage : ./set-version.sh 1.2.3

set -euo pipefail

version="${1:?Usage : $0 <version>}"
cd "$(dirname "${BASH_SOURCE[0]}")"

if [ -f build.gradle ]; then
  sed -i -E "s/^version = '.*'/version = '$version'/" build.gradle
  # sed réussit même s'il n'a rien remplacé
  grep -qxF "version = '$version'" build.gradle \
    || { echo "ERREUR : version non mise à jour dans build.gradle" >&2; exit 1; }
elif [ -f package.json ]; then
  # Met à jour package.json et package-lock.json
  npm version "$version" --no-git-tag-version --allow-same-version
else
  echo "ERREUR : projet non reconnu (ni build.gradle, ni package.json)" >&2
  exit 1
fi
