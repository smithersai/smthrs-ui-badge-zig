#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
NODE_ENV=production node tests/oracle.mjs ./zig-out/bin/ui-badge
