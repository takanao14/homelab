#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
test_root=$(mktemp -d)
trap 'rm -rf -- "$test_root"' EXIT

for source_dir in "$repo_root"/tf/modules/*; do
  module=$(basename "$source_dir")
  test_dir="$test_root/$module"
  echo "=== $module ==="
  cp -R "$source_dir" "$test_dir"
  # Drop local init state so it cannot affect provider selection.
  rm -rf -- "$test_dir"/.terraform*
  # Terragrunt normally injects provider.tf into each module.
  cp "$repo_root/tf/provider.tf" "$test_dir/"

  tofu -chdir="$test_dir" init -backend=false -input=false
  tofu -chdir="$test_dir" validate
  if [[ -d "$test_dir/tests" ]]; then
    tofu -chdir="$test_dir" test
  fi
done
