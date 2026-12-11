#!/usr/bin/env bash
# Copies the addons from this repo (the core stevio-ui and its parts
# stevio-ui-*, #120) into the WoW AddOns folder, one folder each.
# The repo must not live inside the WoW folder: the Battle.net updater runs a
# recursive chmod 777 there that follows symlinks (e.g. .direnv -> /nix/store).
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
addons="${1:-/Applications/World of Warcraft/_forever_/Interface/AddOns}"
addons="${addons%/}"
# Before #120 the target was the addon's own folder.
case "$(basename "$addons")" in
  stevio-ui*) echo "error: give the AddOns folder, not $(basename "$addons") inside it" >&2; exit 1 ;;
esac

case "$src/" in
  "$addons/"*) echo "error: repo lies inside the target ($addons)" >&2; exit 1 ;;
esac

# The same file set as the CurseForge package: .pkgmeta's ignore list, whose
# paths inside an addon folder (stevio-ui/Media/Icon.svg) apply to that addon.
ignored=()
while IFS= read -r path; do
  ignored+=("$path")
done < <(awk '/^ignore:/ { inside = 1; next } /^[^ ]/ { inside = 0 } inside && /^ *- / { sub(/^ *- */, ""); print }' "$src/.pkgmeta")

count=0
for dir in "$src"/stevio-ui*/; do
  name="$(basename "$dir")"
  [ -f "$dir/$name.toc" ] || continue
  dest="$addons/$name"
  # --delete would otherwise wipe a repo that still sits at the target.
  if [ -e "$dest/.git" ]; then
    echo "error: $dest is a git repo, refusing to overwrite it" >&2
    exit 1
  fi
  excludes=(--exclude=.DS_Store)
  for path in "${ignored[@]}"; do
    case "$path" in
      "$name/"*) excludes+=("--exclude=/${path#"$name/"}") ;;
    esac
  done
  mkdir -p "$dest"
  rsync -rlt --delete --delete-excluded "${excludes[@]}" "$dir" "$dest/"
  count=$((count + 1))
done
echo "deployed $count addons to $addons"
