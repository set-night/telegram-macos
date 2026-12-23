#!/bin/bash
set -euo pipefail
out=$1
work=$(mktemp -d)
root=$(cd "$(dirname "$0")/../.." && pwd)
ios=$root/submodules/telegram-ios/submodules
cd "$work"
curl -fsSL --retry 3 -o flatc.zip https://github.com/google/flatbuffers/releases/download/v24.12.23/Linux.flatc.binary.clang++-18.zip
unzip -q flatc.zip
./flatc --version
mkdir -p "$out/FlatSerialization"
./flatc --require-explicit-ids --swift -o "$out/FlatSerialization" "$ios"/TelegramCore/FlatSerialization/Models/*.fbs
ls "$out/FlatSerialization" | wc -l
curl -fsSL --retry 3 -o lean.tar.zst https://github.com/leanprover/lean4/releases/download/v4.36.0/lean-4.36.0-linux.tar.zst
echo "2b7ab1ed8b92d2e6abfaf41344823b510064dbc9c0260cac73eb496ab2dea6eb  lean.tar.zst" | sha256sum -c
tar -xf lean.tar.zst
rm lean.tar.zst
mkdir bin
printf '#!/bin/sh\nnproc\n' > bin/sysctl
chmod +x bin/sysctl
time PATH=$work/bin:$PATH LEAN_TOOLCHAIN=$work/lean-4.36.0-linux bash "$ios/TelegramCore/SyncCore/generate-swiftpm.sh"
cp -R "$ios/TelegramCore/SyncCore/SwiftPMGenerated" "$out/SyncCore"
cp -R "$ios/TelegramCore/Sources/State/Core/SwiftPMGenerated" "$out/SyncCoreBindings"
cp -R "$ios/Postbox/Sources/SwiftPMGenerated" "$out/SyncIndexBindings"
du -sh "$out"/*
