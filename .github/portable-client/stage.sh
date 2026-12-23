#!/bin/bash
set -euo pipefail
generated=$1 output=$2
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
ios=$root/submodules/telegram-ios/submodules
place() { rm -rf "$2"; mkdir -p "$(dirname "$2")"; cp -R "$1" "$2"; }
place "$generated/SyncCore" "$ios/TelegramCore/SyncCore/SwiftPMGenerated"
place "$generated/SyncCoreBindings" "$ios/TelegramCore/Sources/State/Core/SwiftPMGenerated"
place "$generated/SyncIndexBindings" "$ios/Postbox/Sources/SwiftPMGenerated"
place "$generated/FlatSerialization" "$ios/TelegramCore/FlatSerialization/Sources"
python3 "$here/pin.py" "$ios" "$root"
mkdir -p "$output"
python3 -B "$root/tools/portable-client/stage.py" "$output"
