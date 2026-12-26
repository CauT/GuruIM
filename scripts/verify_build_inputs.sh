#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Source exports may omit .git. In a checkout, ignored local files must not mask an incomplete commit.
if [[ -e .git ]]; then
  awk '{print $2}' scripts/build_inputs.sha256 | xargs git ls-files --error-unmatch -- >/dev/null
fi

if ! shasum -a 256 -cq scripts/build_inputs.sha256; then
  echo "Missing or modified build inputs. Check your Git checkout before building." >&2
  exit 1
fi

cd Resources/SharedSupport
for archive in SharedSupport.zip rime-ice.zip; do
  unzip -tq "$archive"
  unzip -p "$archive" custom_phrase.txt | cmp - custom_phrase.txt
done
unzip -p SharedSupport.zip hamster.yaml | cmp - hamster.yaml
echo "Native libraries and bundled input schemas verified."
