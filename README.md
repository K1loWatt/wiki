# wiki

Wiki local hecha con Hugo. Los artículos son carpetas anidadas con Markdown, se
editan con vim y se ven con Hugo en Firefox. La wiki no se sube a ningún sitio:
el servidor solo escucha en `127.0.0.1` y el tema no carga nada de internet.

Los comandos los pone el cliente común **docs** (repo `docs-cli`), que también
usa el blog. Se instala una vez por usuario, aparte de este repo. Este repo
tiene la configuración y el tema de la wiki, y `scripts/wiki.sh`, el script del
proyecto que docs carga.

Funciona en Linux. Necesita `curl`, `tar`, `vim`, `hugo` (0.123 o posterior) y
`firefox`, y docs-cli 0.3.x.

## Instalación

### 1. docs-cli

La wiki necesita docs-cli 0.3.x (desde la 0.3.0). Se instala una vez por
usuario, aparte de este repo, desde su release:

```bash
curl -fsSL https://raw.githubusercontent.com/K1loWatt/docs-cli/main/get.sh | bash -s -- 0.3.0
docs version    # 0.3.0
```

Instala `docs` en `~/.local/bin`. Si esa carpeta no está en tu PATH, añade a
`~/.bashrc`: `export PATH="$HOME/.local/bin:$PATH"`. Si el blog ya lo
instaló, no hace falta repetirlo.

### 2. La wiki

Sin git ni clave de GitHub: el instalador descarga la última release (un
`.tar.gz` público) por HTTPS.

```bash
curl -fsSL https://raw.githubusercontent.com/K1loWatt/wiki/main/scripts/install.sh | bash
curl -fsSL https://raw.githubusercontent.com/K1loWatt/wiki/main/scripts/install.sh | bash -s -- 0.3.0   # una versión concreta
```

Deja la wiki instalada en `~/.local/share/wiki` (scripts, `hugo.toml` y tema)
y el comando en `~/.local/bin/wiki`. Luego:

- comprueba que `docs` está instalado y es compatible con la wiki (docs-cli
  0.3.x, desde la 0.3.0). Si no, para y muestra el comando del paso 1. No
  instala ni cambia docs-cli
- pregunta el alias del proyecto (por defecto, `wiki`) y la ruta de la wiki
  (por defecto, `~/wiki`) y, si no existe, la crea con la portada. Los
  artículos viven ahí, nunca en `~/.local/share/wiki`
- registra la wiki en docs: `docs project add wiki <ruta> ~/.local/share/wiki/scripts/wiki.sh`
- crea el atajo `~/.local/bin/wiki`, que equivale a `docs --wiki`
- comprueba Hugo, que hace falta para `wiki view`: no lo instala, pero si
  falta o es anterior a la 0.123 avisa y muestra cómo instalarlo
  (`sudo apt install hugo` o desde sus releases de GitHub)

### Actualizar

```bash
wiki update            # a la última release
wiki update 0.3.0      # a una versión concreta (o 0.3: la última 0.3.x)
```

O el mismo comando `curl ... | bash` de la instalación. Compara la versión
instalada (`wiki version`) con la release: si son la misma no descarga nada; si
no, sustituye `~/.local/share/wiki` por la nueva y conserva el alias y la ruta
sin preguntar. **No toca los artículos (`content/`) ni `hugo.toml`.** El tema
de la wiki (`themes/wiki-dark`) sí se sustituye por el de la release: los
cambios del tema se hacen en el repo y llegan con una release nueva, no se
editan en la wiki instalada.

### Desde un clon (desarrollo)

```bash
git clone https://github.com/K1loWatt/wiki.git
cd wiki
bash scripts/install.sh
```

Así docs usa `scripts/wiki.sh` del clon y, por defecto, la wiki es la carpeta
del propio repo. Recién clonado, el repo solo trae la configuración
(`hugo.toml`), el tema (`themes/`) y los scripts: no hay `content/` ni las
demás carpetas de Hugo, porque los artículos no se suben nunca (mira [Cómo se
guardan los artículos](#cómo-se-guardan-los-artículos)). El instalador crea
`content/` con la portada. Si prefieres prepararlo a mano, sin el instalador:

```bash
# Las carpetas de un sitio de Hugo. Solo content/ es necesaria; las demás
# (las que crea «hugo new site») sirven para sobrescribir cosas del tema.
mkdir -p content/images archetypes assets data i18n layouts static

# La portada (el artículo «/»)
printf -- '---\ntitle: "Mi wiki"\n---\n\nEsta es la portada.\n' > content/_index.md

hugo server    # compruébalo en http://localhost:1313
```

`hugo new site . --force` no vale aquí: se niega porque `hugo.toml` ya existe.

Vuelve a ejecutarlo para registrar de nuevo: no toca los artículos, y en una
wiki que es un clon de git tampoco el tema. Si mueves la carpeta del clon, los
comandos dejan de funcionar hasta que vuelvas a ejecutar `bash
scripts/install.sh` desde la ruta nueva. Con el mismo alias, el registro se
actualiza a la ruta nueva. Si usas otro alias, el antiguo se queda en docs y lo
quitas a mano: `docs project rm <alias antiguo>`.

### Versión de docs-cli

La wiki funciona con docs-cli 0.3.x: `DOCS_CLI_MIN="0.3.0"` en
`scripts/wiki.sh`. Mientras docs-cli sea 0.x, una versión menor nueva (0.4)
puede romper la compatibilidad, así que la wiki no la acepta: si el `docs`
instalado no es compatible, los comandos de la wiki paran y dicen qué
instalar. Para pasar a otra versión, cambia `DOCS_CLI_MIN`, instálala con el
comando del paso 1, comprueba que los tests pasan y vuelve a ejecutar el
instalador.

## Uso

```bash
wiki new                     # artículo en el primer nivel
wiki new 3                   # artículo dentro del número 3
wiki new linux/redes         # artículo dentro de linux/redes
wiki list                    # árbol numerado
wiki edit 3                  # abre vim (la portada es «/»)
wiki img 3 ~/foto.png        # copia la imagen, la renombra y muestra su Markdown
wiki mv 4 2                  # mete el 4 dentro del 2 (/ = primer nivel)
wiki rm 3                    # borra el artículo y los que tiene dentro
wiki view                    # levanta Hugo y abre Firefox
wiki view linux/redes        # lo mismo, pero abre ese artículo
```

`wiki ...` es lo mismo que `docs --wiki ...`. Los números son los de
`docs list`, que muestra los artículos de todos los proyectos (wiki y blog)
numerados juntos, con una columna que dice de cuál es cada uno; `wiki list`
muestra solo los de la wiki, con esos mismos números. Con un número no hace
falta decir el proyecto: `docs edit 3` o `docs img 3 foto.png` funcionan sea
el 3 de la wiki o del blog. `--wiki` solo hace falta para crear en el primer
nivel (`docs --wiki new`) o para configurar (`docs --wiki path`), y dentro de
la carpeta de la wiki se sobrentiende.

`wiki help` explica todos los comandos. Los números siguen la fecha de
creación, así que no cambian al crear o mover artículos, pero sí pueden cambiar
al borrar.

La ruta de la wiki se guarda en la configuración de docs
(`~/.config/docs-cli/projects`); se cambia con `docs project set wiki dir <ruta>`.

## Cómo se guardan los artículos

El repo es el sitio de Hugo, como en el blog: `hugo.toml`, `content/` y
`themes/` están en la raíz. Los artículos están en `content/`, que Git ignora;
del sitio solo se suben `hugo.toml` y el tema. **Git no guarda ninguna copia de los artículos**, y
`git clean -fdx` (o `-fdX`) los borraría: haz copias de seguridad aparte.

Todos los artículos tienen la misma forma, estén en el nivel que estén:

```text
content/
├── _index.md              portada
└── linux/
    ├── _index.md          artículo «linux»
    ├── images/            sus imágenes
    └── redes/
        ├── _index.md      artículo «linux/redes»
        └── images/
```

- **Imágenes:** `![Esquema](images/esquema.png)`
- **Enlaces entre artículos:** usa la ruta completa, como `[Redes](/linux/redes/)`.
  `wiki mv` no actualiza los enlaces que apuntan al artículo movido.

## Tema

El tema está en `themes/wiki-dark/`. Los colores y las letras son las
variables del principio de `static/css/wiki.css`. Las letras (Bricolage Grotesque para
los títulos, IBM Plex Sans para el texto y JetBrains Mono para el código) van
dentro del tema, en `static/fonts/`, con sus licencias OFL, así que la wiki no
descarga nada de internet. El nombre de la wiki se cambia
en `title`, dentro de `hugo.toml`. Si creas la wiki en otra ruta, se copian
ahí la configuración y el tema, pero no los artículos.

Los cambios del tema se hacen en el repo y se publican con una release:
`wiki update` sustituye el tema de la wiki instalada, así que lo que se edite
ahí a mano se pierde al actualizar.

En la web, la tecla `/` lleva al filtro de artículos, que busca por título.

## Desarrollo y releases

```bash
scripts/test.sh    # tests, en una carpeta temporal
./build.sh         # tests y dist/wiki-<versión>.tar.gz
```

Los tests usan el `docs` instalado. Para probar con una copia de docs-cli:
`DOCS_CLI_DIR=~/docs-cli scripts/test.sh`.

Para publicar una release, sube un tag con la versión:

```bash
git tag v0.3.0
git push origin v0.3.0
```

GitHub Actions toma la versión del tag y la pone en `scripts/wiki.sh` del
paquete (no hace falta cambiar `WIKI_VERSION` antes), instala docs-cli (la
versión de `DOCS_CLI_MIN`), pasa los tests y publica `wiki-0.3.0.tar.gz`, con
los scripts, la configuración y el tema, pero sin los artículos ni el cliente.
Es lo que descargan `install.sh` y `wiki update`. Si los tests fallan, no se
publica nada: borra el tag (`git push --delete origin v0.3.0` y
`git tag -d v0.3.0`), arréglalo y vuelve a subirlo.
