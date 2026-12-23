#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
git config --global url."https://github.com/".insteadOf git@github.com:
ios=submodules/telegram-ios
IOS_COMMIT=$(cat .github/portable-client/ios-commit)
rm -rf $ios
git init -q $ios
git -C $ios remote add origin https://github.com/TelegramMessenger/Telegram-iOS.git
git -C $ios config remote.origin.promisor true
git -C $ios config remote.origin.partialclonefilter blob:none
git -C $ios sparse-checkout set --cone \
    submodules/{SSignalKit,ManagedFile,Utils/RangeSet,Emoji,MediaPreuploadRegistry,SimBindRules,TelegramCore,Postbox,MTProtoRustEngine,sqlcipher,WebProxyTransport,TelegramApi} \
    third-party/lean-runtime third-party/libvpx build-system/lean build-system/SwiftTL
git -C $ios fetch -q --depth 1 --filter=blob:none origin "$IOS_COMMIT"
git -C $ios checkout -q FETCH_HEAD
git -C $ios fetch -q --depth 2 --filter=blob:none origin 52a7bbfe556a16a4d1f94b7f1f655c329ba38bf1
engine=$(git -C $ios rev-parse HEAD:third-party/mtproto-engine)
git init -q $ios/third-party/mtproto-engine
git -C $ios/third-party/mtproto-engine fetch -q --depth 1 https://github.com/TelegramMessenger/mtproto-engine.git "$engine"
git -C $ios/third-party/mtproto-engine checkout -q FETCH_HEAD
vpx=$(git -C $ios rev-parse HEAD:third-party/libvpx/libvpx)
rm -rf $ios/third-party/libvpx/libvpx
git init -q $ios/third-party/libvpx/libvpx
git -C $ios/third-party/libvpx/libvpx fetch -q --depth 1 https://github.com/webmproject/libvpx.git "$vpx"
git -C $ios/third-party/libvpx/libvpx checkout -q FETCH_HEAD
git submodule update --init --depth 1 -- packages/Loom
