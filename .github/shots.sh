set -euo pipefail
root=$PWD; mkdir -p shots icons
cp .github/controls.loom icons/
echo '{"box":{"file":"box.svg"},"tick":{"file":"tick.svg"}}' > icons/icons.json
echo '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 1a11 11 0 1 0 0 22a11 11 0 1 0 0-22zm0 2a9 9 0 1 1 0 18a9 9 0 1 1 0-18z" fill="#8a8a8e" fill-rule="evenodd"/></svg>' > icons/box.svg
echo '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="M12 1a11 11 0 1 0 0 22a11 11 0 1 0 0-22z" fill="#0a84ff"/><path d="M6.5 12.5l4 4l7.5-8.5" fill="none" stroke="#ffffff" stroke-width="2"/></svg>' > icons/tick.svg
shoot() {
  (cd Devkit/desktop && swift build --product LoomDesktop)
  bin=$(cd Devkit/desktop && swift build --show-bin-path)
  for theme in Day Night; do "$bin/LoomDesktop" icons/controls.loom --icons "$root/icons" --theme $theme --size 340x250 --scale 2 --shot "shots/$1-$theme.png"; done
}
shoot after
git checkout HEAD~2 -- Sources Devkit/desktop/Sources
git diff --name-only --no-renames --diff-filter=A HEAD~2 HEAD~1 -- Sources Devkit/desktop/Sources | xargs rm -f
shoot before
git checkout HEAD -- Sources Devkit/desktop/Sources
