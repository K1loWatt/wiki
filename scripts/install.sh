#!/usr/bin/env bash
# Instala y configura la wiki con el cliente común `docs` (docs-cli):
#   - si ya hay un docs compatible (DOCS_CLI_MIN en scripts/wiki.sh), no lo
#     toca; si no lo hay o es más antiguo, instala la última versión
#     compatible desde su release (get.sh de docs-cli, con curl)
#   - pide el alias del proyecto (por defecto, wiki) y la ruta de la wiki
#   - si en esa ruta no hay wiki, la crea con la configuración y el tema de
#     este repo
#     (nunca copia los artículos)
#   - registra la wiki en docs con scripts/wiki.sh:
#       docs project add <alias> <ruta de la wiki> scripts/wiki.sh
#   - crea el atajo ~/.local/bin/wiki  (wiki list = docs --wiki list)
#
# Uso:  bash scripts/install.sh      (vuelve a ejecutarlo para actualizar)
# Nunca modifica los artículos ni el tema de una wiki que ya existe.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$ROOT/scripts/wiki.sh"
# Instalador de docs-cli desde sus releases (se puede cambiar para pruebas)
DOCS_CLI_GET="${DOCS_CLI_GET:-https://raw.githubusercontent.com/K1loWatt/docs-cli/main/get.sh}"
OLD_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/docs-cli/config"   # versión 0.1
LOCAL_BIN="$HOME/.local/bin"

ok()   { printf '\033[1;32m✔\033[0m  %s\n' "$*"; }
warn() { printf '\033[1;33m!\033[0m  %s\n' "$*"; }
die()  { printf '\033[1;31m✘\033[0m  %s\n' "$*" >&2; exit 1; }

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

get_docs() {
    local min series newest
    min="$(sed -n 's/^DOCS_CLI_MIN="\(.*\)"/\1/p' "$SCRIPT")"
    [[ -n "$min" ]] || die "No encuentro DOCS_CLI_MIN en $SCRIPT"
    series="${min%.*}"

    find_docs
    if compatible "$VERSION"; then
        ok "docs $VERSION ya está instalado ($DOCS)"
        return
    fi
    if [[ -n "$VERSION" ]]; then
        newest="$(printf '%s\n%s\n' "$VERSION" "$min" | sort -V | tail -n 1)"
        # Más nuevo que la serie de la wiki: no se cambia, porque otros
        # proyectos (el blog) pueden necesitarlo así
        [[ "$newest" != "$VERSION" ]] \
            || die "Tienes docs $VERSION ($DOCS), pero esta wiki funciona con la $series.x. Actualiza la wiki (git pull) y vuelve a ejecutar el instalador."
        warn "docs $VERSION es antiguo para la wiki: se instala la última $series.x"
    else
        echo "docs no está instalado: se instala la última $series.x"
    fi

    # La salida de get.sh (sus avisos y consejos) no hace falta: el resultado
    # se comprueba y se dice abajo. Sus errores sí se ven.
    curl -fsSL "$DOCS_CLI_GET" | bash -s -- "$series" >/dev/null \
        || die "No se pudo instalar docs-cli. Prueba a mano: curl -fsSL $DOCS_CLI_GET | bash -s -- $series"
    find_docs
    compatible "$VERSION" || die "Se instaló docs-cli, pero no es compatible (${VERSION:-sin versión})"
    ok "docs $VERSION instalado en $DOCS"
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

get_docs

while true; do
    read -r -p "Alias del proyecto en docs [wiki]: " alias
    alias="${alias:-wiki}"
    [[ "$alias" =~ ^[a-z0-9][a-z0-9_-]*$ ]] && break
    warn "Usa minúsculas, números, - y _."
done

# Ruta por defecto: la que ya tenga el alias, la de la versión 0.1 o este repo.
# Si el repo se ha movido con la wiki dentro, la ruta registrada ya no existe,
# docs path falla y se ofrece la nueva.
default="$("$DOCS" -p "$alias" path 2>/dev/null || true)"
if [[ -z "$default" && -f "$OLD_CONF" ]]; then
    default="$(sed -n 's/^DOCS_DIR=//p' "$OLD_CONF" | tr -d '"')"
fi
default="${default:-$ROOT}"

while true; do
    read -r -e -p "Ruta de la wiki [$default]: " dir
    dir="${dir:-$default}"
    dir="${dir/#\~/$HOME}"
    if [[ -f "$dir/content/_index.md" ]]; then
        ok "Se usa la wiki que ya existe"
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

for program in vim hugo firefox; do
    command -v "$program" >/dev/null 2>&1 || warn "$program no está instalado"
done
case ":$PATH:" in
    *":$LOCAL_BIN:"*) ;;
    *) warn "Añade esto a tu ~/.bashrc:  export PATH=\"$LOCAL_BIN:\$PATH\"" ;;
esac
echo "   Prueba:  wiki help   (o  docs --$alias help)"
