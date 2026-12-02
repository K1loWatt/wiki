# wiki.sh — script del proyecto wiki para docs (docs-cli, que se instala
# aparte: https://github.com/K1loWatt/docs-cli).
#
# docs lo carga con source después de sus funciones: aquí solo va lo propio de
# la wiki. Los comandos (new, edit, img, mv, rm, list, view, path) son los
# de docs. scripts/install.sh lo registra:
#   docs project add wiki <ruta de la wiki> <este archivo>
#
# Cada artículo es una carpeta de content/ con _index.md, images/ y, dentro,
# sus artículos hijos. La portada es content/_index.md (el artículo /).

WIKI_VERSION="0.2.0"

# Versión de docs-cli con la que funciona la wiki: cualquier 0.3.x desde la
# 0.3.0. La 0.4 puede romper cosas (docs-cli es 0.x), así que no se acepta.
# Los instaladores instalan exactamente esta versión (la leen de aquí).
DOCS_CLI_MIN="0.3.0"
docs_cli_compatible() {  # $1 = versión de docs → falla si no es compatible
    local IFS=.
    local -a have=($1) need=($DOCS_CLI_MIN)
    [[ "${have[0]}" == "${need[0]}" ]] || return 1
    if (( need[0] == 0 )); then
        (( have[1] == need[1] && have[2] >= need[2] ))
    else
        (( have[1] > need[1] || (have[1] == need[1] && have[2] >= need[2]) ))
    fi
}
docs_cli_compatible "$DOCS_CLI_VERSION" \
    || die "la wiki necesita docs-cli ${DOCS_CLI_MIN%.*}.x (desde la $DOCS_CLI_MIN) y tienes la $DOCS_CLI_VERSION. Vuelve a ejecutar scripts/install.sh de la wiki o instálala con: curl -fsSL https://raw.githubusercontent.com/K1loWatt/docs-cli/main/get.sh | bash -s -- $DOCS_CLI_MIN"

# Los artículos van en content/ directamente (y el sitio es de Hugo: se usan
# los valores por defecto de CONTENT_ROOT, INDEX_FILE y hook_serve)
SECTION=""

hook_usage() {
    cat <<HELP
  version                  versión de la wiki y de docs-cli
  update [versión]         actualiza la wiki a la última release (o a esa);
                           no toca los artículos
HELP
}

# Carpeta de este script (docs lo carga con source y su ruta completa)
WIKI_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

cmd_update() {
    bash "$WIKI_SCRIPTS_DIR/install.sh" update "$@"
}

cmd_version() {
    echo "wiki $WIKI_VERSION (docs-cli $DOCS_CLI_VERSION)"
}
