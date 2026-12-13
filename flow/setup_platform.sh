#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Fetch the SKY130 HD platform files and the gcd example from a pinned
# OpenROAD-flow-scripts commit. They are downloaded, not committed.
set -euo pipefail
cd "$(dirname "$0")"
COMMIT=122fe36e0a435d654791eea9ac736360b24ab3b3
[ -f orfs/.complete ] && exit 0
rm -rf orfs
git init -q orfs
cd orfs
git remote add origin https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts.git
git sparse-checkout set flow/platforms/sky130hd flow/designs/src/gcd flow/util
git fetch -q --depth 1 --filter=blob:none origin "$COMMIT"
git checkout -q FETCH_HEAD
# rcx_patterns.rules in sky130hd is a link into sky130hs, so fetch that one file too
mkdir -p flow/platforms/sky130hs
git show HEAD:flow/platforms/sky130hs/rcx_patterns.rules > flow/platforms/sky130hs/rcx_patterns.rules
touch .complete
