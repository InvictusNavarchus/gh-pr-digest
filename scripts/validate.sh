#!/usr/bin/env bash
# The only list of checks, shared by the pre-release hook, ci.yml, and
# release.yml. It must not modify tracked files: cargo-release would commit the
# changes as part of a release.
set -euo pipefail
cd "$(dirname "$0")/.."

# Use the version in rust-toolchain.toml, not an inherited shell override.
unset RUSTUP_TOOLCHAIN

cargo fmt --check
cargo clippy --locked --all-targets -- -D warnings
cargo test --locked
python3 tests/install.py
