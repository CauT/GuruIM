#!/bin/sh
set -e
cd "${CI_PRIMARY_REPOSITORY_PATH:-$(dirname "$0")/..}"
make verify
