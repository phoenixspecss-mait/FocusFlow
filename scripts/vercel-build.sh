#!/bin/sh
set -eu

flutter_build_dir=$(mktemp -d)
flutter_sdk="$flutter_build_dir/flutter"

git clone --depth 1 --branch 3.35.7 https://github.com/flutter/flutter.git "$flutter_sdk"
"$flutter_sdk/bin/flutter" pub get --enforce-lockfile
"$flutter_sdk/bin/flutter" build web --release --no-pub --no-wasm-dry-run
