#!/usr/bin/env bash
# Comprueba los scripts, pasa los tests y genera dist/wiki-<versión>.tar.gz.
# Lo usa también la pipeline de release. Los artículos no se incluyen.
# Necesita docs (docs-cli) instalado para los tests; mira scripts/test.sh.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

echo "==> Comprobando los scripts"
for script in build.sh scripts/*.sh; do
    bash -n "$script"
done

echo "==> Pasando los tests"
scripts/test.sh

NAME="wiki-$(sed -n 's/^WIKI_VERSION="\(.*\)"/\1/p' scripts/wiki.sh)"
[[ "$NAME" != "wiki-" ]] || { echo "No encuentro WIKI_VERSION en scripts/wiki.sh" >&2; exit 1; }
echo "==> Creando dist/$NAME.tar.gz"
rm -rf dist
mkdir -p "dist/$NAME/scripts"
cp README.md "dist/$NAME/"
# Nunca content/: tiene los artículos, que son privados
cp -r hugo.toml themes "dist/$NAME/"
cp scripts/wiki.sh scripts/install.sh "dist/$NAME/scripts/"
tar -czf "dist/$NAME.tar.gz" --owner=0 --group=0 --numeric-owner -C dist "$NAME"
rm -rf "dist/${NAME:?}"

ls -lh dist
