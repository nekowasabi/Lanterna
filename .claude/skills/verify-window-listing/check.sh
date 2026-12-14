#!/usr/bin/env bash
# Runs the exhaustive listing check (Tests/LanternaTests/ListingPromiseTests.swift).
# Exit 0 = every property holds over the whole domain; exit 1 prints the
# counterexamples per property.
set -euo pipefail
cd "$(dirname "$0")/../../.."
LANTERNA_VERIFY_LISTING=1 bash scripts/test.sh --filter ListingPromise
