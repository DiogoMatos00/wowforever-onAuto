#!/bin/sh
# Builds the player zip: .release/OnAuto-<version>.zip
# It holds one OnAuto/ folder with the .toc, every file the .toc lists,
# LICENSE and the Media/ folder if there is one. Nothing else.
set -eu

root=$(cd "$(dirname "$0")/.." && pwd)
name=OnAuto
toc="$root/$name.toc"

[ -f "$toc" ] || { echo "package: $name.toc not found" >&2; exit 1; }
[ -f "$root/LICENSE" ] || { echo "package: LICENSE not found" >&2; exit 1; }

version=$(sed -n 's/^## Version:[[:space:]]*//p' "$toc" | tr -d '\r' | head -n 1)
[ -n "$version" ] || { echo "package: no '## Version:' line in $name.toc" >&2; exit 1; }

stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/$name"

cp "$toc" "$root/LICENSE" "$stage/$name/"

# Every line of the .toc that is not blank and not a comment or tag is a file.
tr -d '\r' < "$toc" | sed 's/\\/\//g' | while IFS= read -r line; do
    file=$(printf '%s' "$line" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$file" in
        ''|'#'*) continue ;;
    esac
    if [ ! -f "$root/$file" ]; then
        echo "package: $file is listed in $name.toc but does not exist" >&2
        exit 1
    fi
    mkdir -p "$stage/$name/$(dirname "$file")"
    cp "$root/$file" "$stage/$name/$file"
done

if [ -d "$root/Media" ]; then
    cp -R "$root/Media" "$stage/$name/"
fi

mkdir -p "$root/.release"
out="$root/.release/$name-$version.zip"
rm -f "$out"
(cd "$stage" && zip -q -r -X "$out" "$name")
echo "package: built $out"
