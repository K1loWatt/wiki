#!/usr/bin/env bash
# Prueba install.sh, wiki.sh y el tema en una carpeta temporal, sin tocar la
# wiki real. Los comandos en sí (new, mv, rm...) se prueban en docs-cli
# (tests/test.sh de su repo).
#
# Necesita un docs compatible con la wiki: el instalado (docs en el PATH o
# ~/.local/bin/docs) o el de una copia de docs-cli:
#   DOCS_CLI_DIR=~/docs-cli scripts/test.sh
# Ese docs se copia al HOME temporal, como si estuviera instalado.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -n "${DOCS_CLI_DIR:-}" ]]; then
    REAL_DOCS="$DOCS_CLI_DIR/bin/docs"
elif [[ -x "$HOME/.local/bin/docs" ]]; then
    REAL_DOCS="$HOME/.local/bin/docs"
else
    REAL_DOCS="$(command -v docs || true)"
fi
[[ -n "$REAL_DOCS" && -f "$REAL_DOCS" ]] \
    || { echo "Falta docs (docs-cli). Instálalo o usa DOCS_CLI_DIR=<copia de docs-cli>" >&2; exit 1; }
REAL_VERSION="$(bash "$REAL_DOCS" version)"
MIN="$(sed -n 's/^DOCS_CLI_MIN="\(.*\)"/\1/p' "$ROOT/scripts/wiki.sh")"
DOCS_CLI_VERSION="$REAL_VERSION" bash -c 'die() { exit 1; }; source "$1"' _ "$ROOT/scripts/wiki.sh" \
    || { echo "docs $REAL_VERSION ($REAL_DOCS) no es compatible con la wiki (${MIN%.*}.x desde la $MIN)" >&2; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Fuera del PATH las carpetas con un docs: el de los tests es solo el del
# HOME temporal
clean_path=""
IFS=: read -ra path_dirs <<< "$PATH"
for d in "${path_dirs[@]}"; do
    [[ -n "$d" && ! -e "$d/docs" ]] && clean_path="${clean_path:+$clean_path:}$d"
done
PATH="$clean_path"

export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_DATA_HOME="$TMP/data"
unset DOCS_PROJECT DOCS_NAME
mkdir -p "$HOME" "$TMP/bin"
# vim simulado: apunta dónde y con qué archivo se abre
printf '#!/bin/sh\necho "$PWD $*" >> "%s/vim.log"\n' "$TMP" > "$TMP/bin/vim"
chmod +x "$TMP/bin/vim"
export PATH="$TMP/bin:$PATH"
cd "$TMP"   # fuera de cualquier proyecto: docs no lo elige por la carpeta

W="$TMP/mi wiki"
C="$W/content"
DOCS="$HOME/.local/bin/docs"
WIKI="$HOME/.local/bin/wiki"
failed=0

check() {  # $1 = descripción, resto = comando que tiene que funcionar
    local name="$1"; shift
    if "$@"; then echo "  ok    $name"; else echo "  FALLO $name"; failed=1; fi
}
fake_docs() {  # $1 = versión: deja instalado un docs que dice tener esa versión
    mkdir -p "$HOME/.local/bin"
    sed "s/^DOCS_CLI_VERSION=.*/DOCS_CLI_VERSION=\"$1\"/" "$REAL_DOCS" > "$DOCS"
    chmod 755 "$DOCS"
}

# $1 = lo que se escribe en las preguntas, resto = argumentos del atajo wiki
wiki() { local input="$1"; shift; printf '%b' "$input" | "$WIKI" "$@" 2>&1; }
fails_grep() { ! grep -q -- "$1" "$2"; }
has() { grep -qF -- "$2" <<< "$1"; }

# Copia del proyecto con un artículo privado, para comprobar que no se copia
REPO="$TMP/repo"
mkdir -p "$REPO/content/privado"
cp -r "$ROOT/scripts" "$REPO/"
cp -r "$ROOT/hugo.toml" "$ROOT/themes" "$REPO/"
echo privado | tee "$REPO/content/_index.md" > "$REPO/content/privado/_index.md"

# Sin docs: el instalador para, dice cómo instalarlo y no crea nada
out="$(printf '\n\n' | bash "$REPO/scripts/install.sh" 2>&1)"
check "sin docs: para"                  has "$out" "docs (docs-cli) no está instalado"
check "y dice cómo instalarlo"          has "$out" "get.sh | bash -s -- $MIN"
check "y no crea nada"                  test ! -e "$WIKI" -a ! -e "$XDG_CONFIG_HOME/docs-cli/projects"
mkdir -p "$HOME/.local/bin"
install -m 755 "$REAL_DOCS" "$DOCS"     # docs instalado aparte, como dice el README

# La ruta de la versión 0.1 se ofrece por defecto
mkdir -p "$XDG_CONFIG_HOME/docs-cli"
printf 'DOCS_DIR="%s"\n' "$W" > "$XDG_CONFIG_HOME/docs-cli/config"
printf '\n\n' | bash "$REPO/scripts/install.sh" >/dev/null 2>&1
check "install.sh no copia artículos"   test -f "$C/_index.md" -a ! -e "$C/privado"
check "install.sh no copia la portada"  fails_grep privado "$C/_index.md"
check "install.sh crea la wiki"         test -f "$W/themes/wiki-dark/theme.toml"
check "install.sh crea el atajo wiki"   test -x "$WIKI"
check "registra el proyecto en docs"    test "$("$DOCS" --wiki path)" = "$W"
check "con el script de la wiki"        grep -qF "$REPO/scripts/wiki.sh" "$XDG_CONFIG_HOME/docs-cli/projects"
check "el atajo usa el docs instalado"  grep -qF "$DOCS" "$WIKI"
check "la ruta puede tener espacios"    test "$(wiki '' path)" = "$W"
check "wiki.sh añade version"           has "$(wiki '' version)" "wiki $(sed -n 's/^WIKI_VERSION="\(.*\)"/\1/p' "$ROOT/scripts/wiki.sh")"
check "help usa el nombre wiki"         has "$(wiki '' help)" "Uso: wiki <comando>"
check "dentro de la wiki, docs la elige" test "$(cd "$C" && "$DOCS" path)" = "$W"

echo "portada editada" >> "$C/_index.md"
printf '\n\n' | bash "$ROOT/scripts/install.sh" >/dev/null 2>&1
check "reinstalar conserva la wiki"     grep -q "portada editada" "$C/_index.md"

printf 'notas\n%s\n' "$TMP/notas" | bash "$ROOT/scripts/install.sh" >/dev/null 2>&1
check "se puede elegir el alias"        test "$("$DOCS" --notas path)" = "$TMP/notas"
check "el atajo usa el alias elegido"   test "$(wiki '' path)" = "$TMP/notas"
printf '\n\n' | bash "$ROOT/scripts/install.sh" >/dev/null 2>&1   # el atajo vuelve a --wiki

# Mover el repo con la wiki dentro: reinstalar registra la ruta nueva (la
# antigua, si tenía otro alias, se quita a mano con docs project rm)
MOVE="$TMP/mover"
mkdir -p "$MOVE/antes"
cp -r "$ROOT/scripts" "$ROOT/hugo.toml" "$ROOT/themes" "$MOVE/antes/"
export XDG_CONFIG_HOME="$TMP/mover-config"
printf 'movida\n\n' | bash "$MOVE/antes/scripts/install.sh" >/dev/null 2>&1
mv "$MOVE/antes" "$MOVE/despues"
printf 'movida\n\n' | bash "$MOVE/despues/scripts/install.sh" >/dev/null 2>&1
check "tras mover, propone la ruta"     test "$("$DOCS" --movida path)" = "$MOVE/despues"
check "tras mover, usa el script nuevo" grep -qF "$MOVE/despues/scripts/wiki.sh" "$XDG_CONFIG_HOME/docs-cli/projects"
check "tras mover, cambia la ruta"      fails_grep "$MOVE/antes" "$XDG_CONFIG_HOME/docs-cli/projects"
check "tras mover, no recrea la vieja"  test ! -e "$MOVE/antes"
export XDG_CONFIG_HOME="$TMP/config"
printf '\n\n' | bash "$ROOT/scripts/install.sh" >/dev/null 2>&1   # el atajo vuelve a --wiki

# Recién clonado, el proyecto trae el tema pero no content
rm -rf "$REPO/content"
printf 'clon\n\n' | XDG_CONFIG_HOME="$TMP/otra" bash "$REPO/scripts/install.sh" >/dev/null 2>&1
check "funciona recién clonado"         test -f "$REPO/content/_index.md"
check "por defecto usa el repo"        test "$(XDG_CONFIG_HOME="$TMP/otra" "$DOCS" --clon path)" = "$REPO"
printf '\n\n' | bash "$ROOT/scripts/install.sh" >/dev/null 2>&1   # el atajo vuelve a --wiki

# Versiones de docs: la wiki vale con la serie de DOCS_CLI_MIN (p. ej. 0.3.x).
# Si no es compatible, el instalador para, dice cómo instalarla y no la toca.
IFS=. read -r major minor _ <<< "$MIN"
fake_docs "$major.$((minor + 1)).0"
out="$(printf '\n\n' | bash "$ROOT/scripts/install.sh" 2>&1)"
check "docs más nuevo: para"            has "$out" "no es compatible con la wiki"
check "y dice cómo instalar la mínima"  has "$out" "get.sh | bash -s -- $MIN"
check "y no lo cambia"                  test "$("$DOCS" version)" = "$major.$((minor + 1)).0"
check "docs más nuevo: wiki no va"      has "$(wiki '' path)" "la wiki necesita docs-cli $major.$minor.x"
if (( minor > 0 )); then
    fake_docs "$major.$((minor - 1)).9"
    out="$(printf '\n\n' | bash "$ROOT/scripts/install.sh" 2>&1)"
    check "docs antiguo: para"          has "$out" "no es compatible con la wiki"
fi
fake_docs "$MIN"
check "docs con la versión mínima: va" test "$(wiki '' path)" = "$W"
install -m 755 "$REAL_DOCS" "$DOCS"

# Instalar y actualizar desde releases (sin git): releases falsas en file://
REL="$TMP/releases"
make_release() {  # $1 = versión → $REL/v$1/wiki-$1.tar.gz
    local name="wiki-$1" src="$TMP/rel-src"
    rm -rf "$src"; mkdir -p "$src/$name/scripts" "$REL/v$1"
    cp -r "$ROOT/hugo.toml" "$ROOT/themes" "$src/$name/"
    cp "$ROOT/scripts/install.sh" "$src/$name/scripts/"
    sed "s/^WIKI_VERSION=.*/WIKI_VERSION=\"$1\"/" "$ROOT/scripts/wiki.sh" > "$src/$name/scripts/wiki.sh"
    echo "/* $1 */" >> "$src/$name/themes/wiki-dark/static/css/wiki.css"
    tar -czf "$REL/v$1/$name.tar.gz" -C "$src" "$name"
    RELEASES_JSON="${RELEASES_JSON:+$RELEASES_JSON,}{\"tag_name\": \"v$1\", \"draft\": false, \"prerelease\": false}"
    echo "[$RELEASES_JSON]" > "$REL/releases.json"
}
RELEASES_JSON=""
make_release 9.0.0
make_release 9.1.0
export WIKI_RELEASES_URL="file://$REL/releases.json" WIKI_DOWNLOAD_URL="file://$REL"
APP="$XDG_DATA_HOME/wiki"
G="$TMP/descargada"
get() { bash -s -- "$@" < "$ROOT/scripts/install.sh"; }   # como curl | bash

export XDG_CONFIG_HOME="$TMP/get-config"
mv "$WIKI" "$TMP/wiki.atajo"
# Sin atajo, pregunta alias y ruta (aquí, por la entrada, porque no hay terminal)
printf 'wiki\n%s\n' "$G" | bash "$ROOT/scripts/install.sh" update 9.0.0 >/dev/null 2>&1
check "descarga: instala la 9.0.0"      test "$(sed -n 's/^WIKI_VERSION="\(.*\)"/\1/p' "$APP/scripts/wiki.sh")" = 9.0.0
check "descarga: sin artículos en app"  test ! -e "$APP/content"
check "descarga: crea la wiki"          test -f "$G/content/_index.md"
check "descarga: registra su wiki.sh"   grep -qF "$APP/scripts/wiki.sh" "$XDG_CONFIG_HOME/docs-cli/projects"
check "wiki version dice 9.0.0"         has "$(wiki '' version)" "wiki 9.0.0"
echo "mi artículo" >> "$G/content/_index.md"
out="$(get 2>&1)"
check "actualiza a la última"           has "$out" "9.0.0 → 9.1.0"
check "sin preguntar"                   has "$out" "Se mantiene el proyecto 'wiki'"
check "wiki version dice 9.1.0"         has "$(wiki '' version)" "wiki 9.1.0"
check "actualizar conserva artículos"   grep -q "mi artículo" "$G/content/_index.md"
check "actualizar cambia el tema"       grep -qF "/* 9.1.0 */" "$G/themes/wiki-dark/static/css/wiki.css"
check "y quita el anterior"            fails_grep "/* 9.0.0 */" "$G/themes/wiki-dark/static/css/wiki.css"
out="$(get 2>&1)"
check "si está al día, no descarga"     fails_grep "Descargando" <(echo "$out")
out="$(wiki '' update 9.0 2>&1)"
check "wiki update <versión>"           has "$(wiki '' version)" "wiki 9.0.0"
out="$(get 7 2>&1)"
check "versión que no existe: para"     has "$out" "no hay ninguna release 7"
check "y deja la instalada"             has "$(wiki '' version)" "wiki 9.0.0"
out="$(printf 'otra\n%s\n' "$APP" | bash "$APP/scripts/install.sh" 2>&1)"
check "no deja usar la carpeta de app"  has "$out" "se sustituye al actualizar"
unset WIKI_RELEASES_URL WIKI_DOWNLOAD_URL
export XDG_CONFIG_HOME="$TMP/config"
mv "$TMP/wiki.atajo" "$WIKI"

# Hugo: no se instala, pero se dice cómo si falta o es antiguo
printf '#!/bin/sh\necho "hugo v0.110.0 linux/amd64"\n' > "$TMP/bin/hugo"; chmod +x "$TMP/bin/hugo"
out="$(printf '\n\n' | bash "$ROOT/scripts/install.sh" 2>&1)"
check "hugo antiguo: avisa"             has "$out" "hugo 0.110.0 es antiguo"
check "y dice cómo instalarlo"          has "$out" "sudo apt install hugo"
printf '#!/bin/sh\necho "hugo v0.131.0+extended linux/amd64"\n' > "$TMP/bin/hugo"
out="$(printf '\n\n' | bash "$ROOT/scripts/install.sh" 2>&1)"
check "hugo nuevo: no avisa"            fails_grep "hugo" <(grep '!' <<< "$out")
rm "$TMP/bin/hugo"
out="$(printf '\n\n' | PATH="$TMP/bin:/usr/bin:/bin" bash "$ROOT/scripts/install.sh" 2>&1)"
if ! PATH="$TMP/bin:/usr/bin:/bin" command -v hugo >/dev/null; then
    check "sin hugo: avisa"             has "$out" "hugo no está instalado"
fi

wiki 'Linux\nn\n' new >/dev/null
wiki 'Redes\nn\n' new linux >/dev/null
check "wiki new anida"                  test -f "$C/linux/redes/_index.md" -a -d "$C/linux/redes/images"
echo x > "$TMP/foto.png"
wiki 'esquema\n' img linux/redes "$TMP/foto.png" >/dev/null
: > "$TMP/vim.log"
wiki '' edit linux/redes
check "wiki edit abre vim"              test "$(cat "$TMP/vim.log")" = "$C ./linux/redes/_index.md"

if command -v hugo >/dev/null 2>&1; then
    printf '\n![Esquema](images/esquema.png)\n' >> "$C/linux/redes/_index.md"
    hugo --source "$W" --destination "$TMP/web" --panicOnWarning >"$TMP/hugo.log" 2>&1 \
        || cat "$TMP/hugo.log"
    check "hugo genera los anidados"    test -f "$TMP/web/linux/redes/index.html"
    check "hugo publica las imágenes"   test -f "$TMP/web/linux/redes/images/esquema.png"
    check "hugo enlaza las imágenes"    grep -q 'src="images/esquema.png"' "$TMP/web/linux/redes/index.html"
else
    echo "  (hugo no está instalado: no se prueba la web)"
fi

(( failed == 0 )) && echo "Todo correcto"
exit "$failed"
