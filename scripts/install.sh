#!/usr/bin/env bash
# Instala, actualiza y configura la wiki. No hace falta git ni clave de GitHub:
# descarga la release (un .tar.gz público) por HTTPS.
#
#   curl -fsSL https://raw.githubusercontent.com/K1loWatt/wiki/main/scripts/install.sh | bash
#   curl -fsSL .../install.sh | bash -s -- 0.3.0     # una versión concreta
#   wiki update [versión]                            # lo mismo, ya instalada
#   bash scripts/install.sh                          # desde un clon del repo
#
# Al descargar (sin argumentos por curl, o con «update»):
#   - mira la última release (o la pedida) y la versión instalada; si son la
#     misma, no descarga nada
#   - instala la release en ~/.local/share/wiki (scripts, hugo.toml y tema;
#     nunca artículos) y sigue con la configuración de esa copia
#   - si la wiki ya estaba configurada, no pregunta: conserva alias y ruta
#
# La configuración (desde la copia instalada o desde un clon):
#   - comprueba que docs (docs-cli) está instalado y es compatible
#     (DOCS_CLI_MIN en scripts/wiki.sh); si no, para y dice cómo instalarlo.
#     docs-cli no se instala aquí: mira el README
#   - pide el alias del proyecto (por defecto, wiki) y la ruta de la wiki
#   - si en esa ruta no hay wiki, la crea con la configuración y el tema
#     (nunca copia los artículos); si ya hay una, actualiza su tema
#     (themes/wiki-dark) salvo que la wiki sea un clon de git
#   - registra la wiki en docs con scripts/wiki.sh:
#       docs project add <alias> <ruta de la wiki> scripts/wiki.sh
#   - crea el atajo ~/.local/bin/wiki  (wiki list = docs --wiki list)
#
# Nunca modifica los artículos (content/) ni hugo.toml de una wiki que ya existe.
#
# Variables (para pruebas o forks):
#   WIKI_REPO          usuario/repo en GitHub (K1loWatt/wiki)
#   WIKI_RELEASES_URL  JSON con la lista de releases (API de GitHub)
#   WIKI_DOWNLOAD_URL  base de las descargas; se le añade
#                      /v<versión>/wiki-<versión>.tar.gz
set -euo pipefail

REPO="${WIKI_REPO:-K1loWatt/wiki}"
RELEASES_URL="${WIKI_RELEASES_URL:-https://api.github.com/repos/$REPO/releases?per_page=100}"
DOWNLOAD_URL="${WIKI_DOWNLOAD_URL:-https://github.com/$REPO/releases/download}"
APP="${XDG_DATA_HOME:-$HOME/.local/share}/wiki"    # copia instalada de la wiki
OLD_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/docs-cli/config"   # versión 0.1
LOCAL_BIN="$HOME/.local/bin"

ok()   { printf '\033[1;32m✔\033[0m  %s\n' "$*"; }
warn() { printf '\033[1;33m!\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31m✘\033[0m  %s\n' "$*" >&2; exit 1; }

wiki_version() {  # $1 = wiki.sh → su WIKI_VERSION
    [[ -f "$1" ]] && sed -n 's/^WIKI_VERSION="\(.*\)"/\1/p' "$1"
}

# --- Descarga e instalación de la release -----------------------------------

# Deja en VERSION_WANTED la release que hay que instalar: la última, o la
# última que encaja con $1 (0.3 → la última 0.3.x; 0.3.0 → esa misma)
pick_release() {
    local wanted="$1" releases versions
    [[ -z "$wanted" || "$wanted" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]] \
        || die "versión no válida: '$wanted' (usa 0.3, 0.3.0 o nada para la última)"
    # Sin jq: cada release del JSON tiene su "tag_name" antes que "prerelease"
    releases="$(curl -fsSL "$RELEASES_URL")" \
        || die "no se pudo leer la lista de releases ($RELEASES_URL)"
    versions="$(tr -d '\n' <<< "$releases" \
        | grep -oE '"tag_name": *"v[0-9]+\.[0-9]+\.[0-9]+"[^}]*"draft": *false[^}]*"prerelease": *false' \
        | sed -E 's/^"tag_name": *"v([^"]+)".*/\1/' | sort -uV)" || true
    [[ -n "$versions" ]] || die "no hay ninguna release publicada en $REPO"
    if [[ -z "$wanted" ]]; then
        VERSION_WANTED="$(tail -n 1 <<< "$versions")"
    else
        VERSION_WANTED="$(grep -E "^${wanted//./\\.}(\.|$)" <<< "$versions" | tail -n 1)" || true
        [[ -n "$VERSION_WANTED" ]] \
            || die "no hay ninguna release $wanted de la wiki (hay: $(tr '\n' ' ' <<< "$versions"))"
    fi
}

# Descarga la release $1 y la deja en $APP, sustituyendo la anterior
download_release() {
    local version="$1" name="wiki-$1" tmp
    tmp="$(mktemp -d)"
    DOWNLOAD_TMP="$tmp"
    trap 'rm -rf "$DOWNLOAD_TMP"' EXIT
    echo "Descargando $name..."
    curl -fsSL -o "$tmp/$name.tar.gz" "$DOWNLOAD_URL/v$version/$name.tar.gz" \
        || die "no se pudo descargar $DOWNLOAD_URL/v$version/$name.tar.gz"
    mkdir "$tmp/x"
    tar -xzf "$tmp/$name.tar.gz" -C "$tmp/x"
    [[ "$(wiki_version "$tmp/x/$name/scripts/wiki.sh")" == "$version" \
        && -f "$tmp/x/$name/scripts/install.sh" ]] \
        || die "la release $version no trae scripts/wiki.sh $version y scripts/install.sh"
    # Cambio de golpe: la copia anterior solo se borra si la nueva está en su sitio
    mkdir -p "$(dirname "$APP")"
    rm -rf "$APP.new" "$APP.old"
    mv "$tmp/x/$name" "$APP.new"
    [[ ! -e "$APP" ]] || mv "$APP" "$APP.old"
    mv "$APP.new" "$APP"
    rm -rf "$APP.old"
    ok "Wiki $version instalada en $APP"
}

# install.sh [update] [versión]: instala o actualiza la copia de $APP y la
# configura con su propio install.sh (el de la versión nueva)
update() {
    local installed
    for program in curl tar; do
        command -v "$program" >/dev/null 2>&1 || die "falta $program"
    done
    pick_release "${1:-}"
    installed="$(wiki_version "$APP/scripts/wiki.sh" || true)"
    if [[ "$installed" == "$VERSION_WANTED" ]]; then
        ok "La wiki $installed ya está instalada ($APP)"
    else
        [[ -z "$installed" ]] || echo "Actualizando la wiki: $installed → $VERSION_WANTED"
        download_release "$VERSION_WANTED"
    fi
    # Las preguntas, si hacen falta, van a la terminal: con curl | bash la
    # entrada es el propio script
    if [[ -n "${PIPED:-}" ]] && { : < /dev/tty; } 2>/dev/null; then
        WIKI_KEEP=1 bash "$APP/scripts/install.sh" < /dev/tty
    else
        WIKI_KEEP=1 bash "$APP/scripts/install.sh"
    fi
}

# --- Configuración con docs --------------------------------------------------

# ¿Vale esta versión de docs para la wiki? Lo decide scripts/wiki.sh, que
# para (die) si no es compatible.
compatible() {
    [[ -n "$1" ]] || return 1
    DOCS_CLI_VERSION="$1" bash -c 'die() { exit 1; }; source "$1"' _ "$SCRIPT" 2>/dev/null
}

# Deja en DOCS el docs instalado, si lo hay, y en VERSION su versión
find_docs() {
    DOCS=""
    if [[ -x "$LOCAL_BIN/docs" ]]; then
        DOCS="$LOCAL_BIN/docs"
    else
        DOCS="$(command -v docs 2>/dev/null || true)"
    fi
    VERSION=""
    [[ -z "$DOCS" ]] || VERSION="$("$DOCS" version 2>/dev/null || true)"
}

# docs tiene que estar instalado y ser compatible; si no, se para aquí
check_docs() {
    local min install
    min="$(sed -n 's/^DOCS_CLI_MIN="\(.*\)"/\1/p' "$SCRIPT")"
    [[ -n "$min" ]] || die "No encuentro DOCS_CLI_MIN en $SCRIPT"
    install="curl -fsSL https://raw.githubusercontent.com/K1loWatt/docs-cli/main/get.sh | bash -s -- $min"

    find_docs
    if compatible "$VERSION"; then
        ok "docs $VERSION instalado ($DOCS)"
        return
    fi
    [[ -n "$DOCS" ]] || die "docs (docs-cli) no está instalado. Instálalo y vuelve a ejecutar este script:
   $install"
    die "docs $VERSION ($DOCS) no es compatible con la wiki, que necesita la ${min%.*}.x desde la $min. Instala la $min y vuelve a ejecutar este script:
   $install"
}

create_home() {
    mkdir -p "$dir/content/images"
    cat > "$dir/content/_index.md" <<MD
---
title: "Mi wiki"
---

Esta es la portada. Cámbiala con \`wiki edit /\`.

\`\`\`bash
wiki new            # artículo en el primer nivel
wiki new 1          # artículo dentro del número 1 de «wiki list»
\`\`\`
MD
    ok "Wiki creada"
}

# Pone en la wiki $dir el tema de esta copia (el tema se cambia en el repo y
# llega con cada release). Los artículos y hugo.toml no se tocan. En un clon
# de git el tema es el del repo, así que se deja.
update_theme() {
    [[ "$(cd "$dir" && pwd)" != "$ROOT" && ! -e "$dir/.git" ]] || return 0
    [[ -d "$ROOT/themes/wiki-dark" ]] || return 0
    if [[ -d "$dir/themes/wiki-dark" ]] \
        && diff -rq "$dir/themes/wiki-dark" "$ROOT/themes/wiki-dark" >/dev/null 2>&1; then
        return 0
    fi
    rm -rf "$dir/themes/wiki-dark"
    mkdir -p "$dir/themes"
    cp -r "$ROOT/themes/wiki-dark" "$dir/themes/wiki-dark"
    ok "Tema actualizado"
}

# Hugo (para wiki view) no se instala aquí: si falta o es antiguo, se dice
# cómo instalarlo
HUGO_MIN="0.123.0"
check_hugo() {
    local have install="sudo apt install hugo   (o descárgalo de https://github.com/gohugoio/hugo/releases)"
    if ! command -v hugo >/dev/null 2>&1; then
        warn "hugo no está instalado (hace falta para «wiki view», $HUGO_MIN o posterior). Instálalo con:
   $install"
        return 0
    fi
    have="$(hugo version 2>/dev/null | grep -oE 'v[0-9]+\.[0-9]+\.[0-9]+' | head -n 1)"
    have="${have#v}"
    if [[ -z "$have" ]] || [[ "$(printf '%s\n%s\n' "$HUGO_MIN" "$have" | sort -V | head -n 1)" != "$HUGO_MIN" ]]; then
        warn "hugo ${have:-de versión desconocida} es antiguo: la wiki necesita $HUGO_MIN o posterior. Actualízalo con:
   $install"
    fi
}

# Con WIKI_KEEP=1 (al actualizar): el alias del atajo ~/.local/bin/wiki y su
# ruta en docs, si siguen valiendo; así no se pregunta nada
kept_project() {
    local a d
    [[ "${WIKI_KEEP:-}" == 1 && -f "$LOCAL_BIN/wiki" ]] || return 1
    a="$(sed -n 's/^DOCS_NAME=wiki exec .* --\([a-z0-9_-]*\) .*/\1/p' "$LOCAL_BIN/wiki")"
    [[ -n "$a" ]] || return 1
    d="$("$DOCS" -p "$a" path 2>/dev/null)" || return 1
    [[ -f "$d/content/_index.md" ]] || return 1
    alias="$a" dir="$d"
}

configure() {
    check_docs

    if kept_project; then
        ok "Se mantiene el proyecto '$alias' ($dir)"
        update_theme
    else
        while true; do
            read -r -p "Alias del proyecto en docs [wiki]: " alias
            alias="${alias:-wiki}"
            [[ "$alias" =~ ^[a-z0-9][a-z0-9_-]*$ ]] && break
            warn "Usa minúsculas, números, - y _."
        done

        # Ruta por defecto: la que ya tenga el alias, la de la versión 0.1, la
        # de esta copia o, si es la instalada (que se sustituye al
        # actualizar), ~/wiki. Si el repo se ha movido con la wiki dentro, la
        # ruta registrada ya no existe, docs path falla y se ofrece la nueva.
        default="$("$DOCS" -p "$alias" path 2>/dev/null || true)"
        if [[ -z "$default" && -f "$OLD_CONF" ]]; then
            default="$(sed -n 's/^DOCS_DIR=//p' "$OLD_CONF" | tr -d '"')"
        fi
        if [[ -z "$default" ]]; then
            if [[ "$ROOT" == "$APP" ]]; then default="$HOME/wiki"; else default="$ROOT"; fi
        fi

        while true; do
            read -r -e -p "Ruta de la wiki [$default]: " dir
            dir="${dir:-$default}"
            dir="${dir/#\~/$HOME}"
            if [[ -d "$dir" && "$(cd "$dir" && pwd)" == "$APP" ]]; then
                warn "'$dir' es donde se instala la wiki y se sustituye al actualizar. Elige otra."
                continue
            elif [[ -f "$dir/content/_index.md" ]]; then
                ok "Se usa la wiki que ya existe"
                update_theme
                break
            elif [[ ! -e "$dir" || ( -d "$dir" && -z "$(ls -A "$dir")" ) ]]; then
                mkdir -p "$dir"
                cp -r "$ROOT/hugo.toml" "$ROOT/themes" "$dir/"
                create_home
                break
            elif [[ -d "$dir/themes/wiki-dark" ]]; then
                # repo recién clonado: trae el tema, pero no content (está en .gitignore)
                create_home
                break
            fi
            warn "'$dir' no es una wiki ni una carpeta vacía. Prueba otra vez."
        done
    fi

    "$DOCS" project add -f "$alias" "$dir" "$SCRIPT" >/dev/null
    ok "Proyecto '$alias' registrado en docs: $(cd "$dir" && pwd)"

    # Atajo: wiki <comando> = docs --<alias> <comando>
    mkdir -p "$LOCAL_BIN"
    cat > "$LOCAL_BIN/wiki" <<SH
#!/bin/sh
# Generado por scripts/install.sh de la wiki: atajo de «docs --$alias»
DOCS_NAME=wiki exec "$DOCS" --$alias "\$@"
SH
    chmod 755 "$LOCAL_BIN/wiki"
    ok "Atajo instalado: $LOCAL_BIN/wiki  (= docs --$alias)"
    ok "Wiki $(wiki_version "$SCRIPT") lista"

    for program in vim firefox; do
        command -v "$program" >/dev/null 2>&1 || warn "$program no está instalado"
    done
    check_hugo
    case ":$PATH:" in
        *":$LOCAL_BIN:"*) ;;
        *) warn "Añade esto a tu ~/.bashrc:  export PATH=\"$LOCAL_BIN:\$PATH\"" ;;
    esac
    echo "   Prueba:  wiki help   (o  docs --$alias help)"
}

# Todo va en funciones y se ejecuta aquí, al final: con curl | bash, bash ya
# ha leído el script entero antes de empezar
main() {
    # Con curl | bash no hay archivo: se descarga la release
    local self="${BASH_SOURCE[0]:-}"
    ROOT=""
    if [[ -n "$self" && -f "$self" ]]; then
        ROOT="$(cd "$(dirname "$self")/.." && pwd)"
    fi
    if [[ -z "$ROOT" || ! -f "$ROOT/scripts/wiki.sh" ]]; then
        PIPED=1
        [[ "${1:-}" != update ]] || shift
        update "$@"
    elif [[ "${1:-}" == update ]]; then
        shift
        update "$@"
    else
        (( $# == 0 )) || die "uso: install.sh [update [versión]]"
        SCRIPT="$ROOT/scripts/wiki.sh"
        configure
    fi
}

main "$@"
