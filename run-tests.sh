#!/usr/bin/env bash
#
# Exécute les tests unitaires du projet (Angular/npm ou Java/Gradle, détecté
# automatiquement) et place les rapports JUnit XML dans test-results/.
#
# Usage : ./run-tests.sh [dossier_du_projet]   (par défaut : dossier du script)
#
# Codes de sortie :
#   0      tous les tests passent
#   2      prérequis manquant ou projet non reconnu : tests non lancés
#   autre  échec des tests, de la compilation ou de la génération des rapports

set -euo pipefail

RESULTS_DIR="test-results"

fail() {
  echo "ERREUR : $1" >&2
  exit "${2:-2}"
}

# --- Angular / npm ----------------------------------------------------------

check_npm() {
  command -v node >/dev/null || fail "Node.js est introuvable."
  command -v npm >/dev/null || fail "npm est introuvable."

  # Angular 20 exige Node ^20.19, ^22.12 ou >=24
  node -e '
    const [major, minor] = process.versions.node.split(".").map(Number);
    const ok = (major === 20 && minor >= 19) || (major === 22 && minor >= 12) || major >= 24;
    process.exit(ok ? 0 : 1);
  ' || fail "Node $(node -v) n'est pas compatible (^20.19, ^22.12 ou >=24 requis)."

  # Karma lit CHROME_BIN, sinon il cherche google-chrome ; on accepte aussi Chromium
  if [ -z "${CHROME_BIN:-}" ]; then
    CHROME_BIN=$(command -v google-chrome || command -v google-chrome-stable \
      || command -v chromium || command -v chromium-browser) \
      || fail "Chrome/Chromium est introuvable : installez-le ou définissez CHROME_BIN."
    export CHROME_BIN
  fi
  [ -x "$CHROME_BIN" ] || fail "CHROME_BIN ne désigne pas un exécutable : $CHROME_BIN"

  # Installer les dépendances si elles sont absentes ou plus anciennes que le lockfile
  if [ ! -f node_modules/.package-lock.json ] \
    || [ package-lock.json -nt node_modules/.package-lock.json ]; then
    echo "==> Installation des dépendances npm"
    npm ci --cache .npm --prefer-offline || fail "l'installation des dépendances npm a échoué."
  fi
}

# --- Java / Gradle ----------------------------------------------------------

check_gradle() {
  [ -x gradlew ] || fail "gradlew est absent ou non exécutable (chmod +x gradlew)."

  # Comme gradlew, JAVA_HOME est prioritaire sur le PATH
  local java_cmd="java" version
  if [ -n "${JAVA_HOME:-}" ]; then java_cmd="$JAVA_HOME/bin/java"; fi
  command -v "$java_cmd" >/dev/null || fail "Java est introuvable (JDK 21 requis)."

  version=$("$java_cmd" -version 2>&1 | awk -F'"' '/version/ {print $2}')
  [ "${version%%.*}" -ge 21 ] 2>/dev/null || fail "Java $version détecté, JDK 21 requis."
  # Les dépendances du projet sont téléchargées par Gradle lui-même
}

# --- Programme principal ----------------------------------------------------

cd "${1:-$(dirname "${BASH_SOURCE[0]}")}" || fail "dossier inaccessible : ${1:-}"

# REPORTS_DIR : dossier où l'outil de test écrit ses rapports JUnit
if [ -f build.gradle ]; then
  PROJECT_TYPE="gradle"
  REPORTS_DIR="build/test-results/test"
  TEST_CMD=(./gradlew clean test)
elif [ -f package.json ]; then
  PROJECT_TYPE="npm"
  REPORTS_DIR="$RESULTS_DIR" # karma.conf.js (junitReporter.outputDir) y écrit directement
  TEST_CMD=(npm test)
else
  fail "projet non reconnu dans $PWD (ni build.gradle, ni package.json)."
fi
echo "==> Projet détecté : $PROJECT_TYPE ($PWD)"

# Nettoyer d'abord : un ancien rapport ne doit jamais passer pour un résultat récent
rm -rf "$RESULTS_DIR" "$REPORTS_DIR"

"check_$PROJECT_TYPE"

echo "==> Lancement des tests : ${TEST_CMD[*]}"
status=0
"${TEST_CMD[@]}" || status=$?

# Collecter les rapports même en cas d'échec : c'est là qu'ils sont le plus utiles
mkdir -p "$RESULTS_DIR"
if [ "$REPORTS_DIR" != "$RESULTS_DIR" ] && [ -d "$REPORTS_DIR" ]; then
  find "$REPORTS_DIR" -name '*.xml' -exec cp {} "$RESULTS_DIR/" \;
fi
count=$(find "$RESULTS_DIR" -name '*.xml' | wc -l)

if [ "$status" -ne 0 ]; then
  echo "==> ÉCHEC (code $status), $count rapport(s) dans $RESULTS_DIR/" >&2
  exit "$status"
fi
[ "$count" -gt 0 ] || fail "aucun rapport JUnit n'a été généré." 1
echo "==> SUCCÈS, $count rapport(s) dans $RESULTS_DIR/"
