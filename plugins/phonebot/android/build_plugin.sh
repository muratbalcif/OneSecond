#!/usr/bin/env sh
# Debug phone install only. Do not run this for a Play AAB.
set -eu
cd "$(dirname "$0")"
../../../android/build/gradlew -p . installPlugin --console=plain
