#!/usr/bin/env bash
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
base=3c44385e90cbad0b29531cb0e3bf9ff41a295abe
ios_path=submodules/telegram-ios
phone_path=submodules/libphonenumber

die() { printf '%s\n' "$*" >&2; exit 1; }

case ${1:-} in
stage)
    [[ $# -ge 4 && $# -le 5 ]] || die "Usage: $0 stage TELEGRAM_GIT REVISION NEW_DIR [PATCH]"
    source_git=$2
    revision=$(git -C "$source_git" rev-parse --verify "$3^{commit}")
    patch=${5:-}
    if [[ -n "$patch" ]]; then
        patch=$(cd "$(dirname "$patch")" && pwd)/$(basename "$patch")
        [[ -f "$patch" ]] || die "Missing patch: $patch"
    fi
    ios_pin=$(git -C "$source_git" rev-parse "$revision:$ios_path")
    loom_pin=$(git -C "$source_git" rev-parse "$revision:packages/Loom")
    [[ "$ios_pin" == edcf15188e249e0521697924ab987a5a30619e46 ]] || die "Unexpected telegram-ios pin: $ios_pin"
    [[ "$loom_pin" == c46cc0d8b602ed2019d4a7eaa8f8ef03751014a9 ]] || die "Unexpected Loom pin: $loom_pin"
    mkdir "$4"
    stage=$(cd "$4" && pwd)
    if [[ ${R04_USE_SPARSE_INDEX:-0} == 1 ]]; then
        [[ $(git -C "$source_git" config --bool core.sparseCheckout) == true ]] || die "Expected a sparse checkout"
        [[ $(git -C "$source_git" rev-parse HEAD) == "$revision" ]] || die "Sparse checkout HEAD differs from requested revision"
        git -C "$source_git" diff --cached --quiet "$revision" || die "Sparse index differs from requested revision"
        git -C "$source_git" checkout-index --all --prefix="$stage/"
    else
        git -C "$source_git" archive "$revision" \
            packages/{BoundedInflate,DocumentXPC,PlatformMac,PlatformServices,Svg,SwiftMath} \
            packages/LoomTelegramAPI/{Package.swift,Sources/TextDetection} |
            tar -xm -C "$stage"
    fi
    {
        printf 'reference=%s\nrevision=%s\ntelegram-ios=%s\nloom=%s\n' "$base" "$revision" "$ios_pin" "$loom_pin"
        if [[ -n "$patch" ]]; then
            git -C "$stage" apply --check "$patch"
            git -C "$stage" apply "$patch"
            printf 'patch=%s\n' "$(git hash-object "$patch")"
        fi
        if [[ -n "${R04_IOS_REPO:-}" ]]; then
            ios_repo=$R04_IOS_REPO
            [[ $(git -C "$ios_repo" rev-parse --verify "$ios_pin^{commit}") == "$ios_pin" ]] ||
                die "R04_IOS_REPO lacks required commit $ios_pin"
            [[ $(git -C "$ios_repo" cat-file -t "$ios_pin:$phone_path") == tree ]] ||
                die "Expected tracked tree $phone_path at $ios_pin"
            mkdir -p "$stage/$ios_path"
            git -C "$ios_repo" archive "$ios_pin" "$phone_path" | tar -xm -C "$stage/$ios_path"
            git -C "$ios_repo" cat-file -e "$ios_pin:$phone_path/Package.swift"
            printf 'phone-tree=%s\n' "$(git -C "$ios_repo" rev-parse "$ios_pin:$phone_path")"
        else
            printf 'phone-tree=excluded (narrow subject-only fixture run)\n'
        fi
    } > "$stage/PROVENANCE"
    python3 "$here/project.py" "$stage"
    cp "$here/R04SubjectVisionTests.swift" "$stage/packages/DocumentXPC/Tests/DocumentXPCTests/"
    cat "$stage/PROVENANCE"
    du -sh "$stage"
    ;;
run)
    [[ $# -ge 2 && $# -le 3 ]] || die "Usage: $0 run STAGE_DIR [--original]"
    [[ ${3:-} == "" || ${3:-} == --original ]] || die "Unknown option: $3"
    [[ $(uname -s) == Darwin ]] || die "Run on macOS 15"
    [[ $(sw_vers -productVersion) == 15.* ]] || die "Expected macOS 15"
    stage=$(cd "$2" && pwd)
    cat "$stage/PROVENANCE"
    sw_vers
    uname -m
    xcodebuild -version
    xcrun swift --version
    run_tests() {
        name=$1
        log="$stage/$(printf '%s' "$name" | tr / _).log"
        if ! xcrun swift test --package-path "$stage/packages/DocumentXPC" --scratch-path "$stage/build" \
            --jobs 2 --filter "$name" 2>&1 | tee "$log"; then
            return 1
        fi
        grep -Eq 'Executed [1-9][0-9]* tests?, with 0 failures' "$log"
    }
    wire_status=0
    run_tests DocumentSubjectLiftingTests/testColorSpacesMetadataAndSurfaceRowBounds || wire_status=1
    if [[ ${R04_WIRE_ONLY:-0} == 1 ]]; then
        run_tests R04SubjectVisionTests/testBlankImageConsumesRealRequestAndReturnsNoSubject || wire_status=1
        exit "$wire_status"
    fi
    vision_status=0
    run_tests R04SubjectVisionTests || vision_status=1
    if [[ ${3:-} == --original ]]; then
        run_tests DocumentSubjectLiftingTests || vision_status=1
    fi
    (( wire_status == 0 && vision_status == 0 ))
    ;;
*)
    die "Usage: $0 {stage TELEGRAM_GIT REVISION NEW_DIR [PATCH]|run STAGE_DIR [--original]}"
    ;;
esac
