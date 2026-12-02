(() => {
  const input = document.getElementById("filtro");
  const empty = document.getElementById("sin-resultados");
  const roots = [...document.querySelectorAll("nav > .tree > li")];
  const branches = [...document.querySelectorAll(".tree details")];
  const initiallyOpen = new Map(branches.map((branch) => [branch, branch.open]));

  // Sin mayúsculas ni tildes: «pagina» encuentra «Página».
  const normalize = (text) =>
    text.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLowerCase();

  // Un artículo se ve si coincide él, uno de sus padres o uno de sus hijos.
  function filter(item, query, parentMatches) {
    const link = item.querySelector("a");
    const matches = parentMatches || normalize(link.textContent).includes(query);
    const children = item.querySelectorAll(":scope > details > .tree > li");
    let childVisible = false;
    for (const child of children) {
      childVisible = filter(child, query, matches) || childVisible;
    }
    item.hidden = !(matches || childVisible);
    return !item.hidden;
  }

  input.addEventListener("input", () => {
    const query = normalize(input.value.trim());
    let visible = 0;
    for (const item of roots) visible += filter(item, query, false) ? 1 : 0;
    for (const branch of branches) {
      branch.open = query ? true : initiallyOpen.get(branch);
    }
    empty.hidden = !query || visible > 0;
  });

  const menu = document.querySelector(".menu");
  const sidebar = document.querySelector(".sidebar");
  function toggleMenu(open) {
    sidebar.classList.toggle("open", open);
    menu.setAttribute("aria-expanded", String(open));
  }
  menu.addEventListener("click", () => toggleMenu(!sidebar.classList.contains("open")));

  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && document.activeElement === input) {
      input.value = "";
      input.dispatchEvent(new Event("input"));
      input.blur();
      return;
    }
    const typing = event.target.closest?.("input, textarea, [contenteditable]");
    if (event.key === "/" && !typing && !event.ctrlKey && !event.metaKey && !event.altKey) {
      event.preventDefault();
      toggleMenu(true);
      input.focus();
    }
  });

  // Alertas al estilo de GitHub: una cita que empieza por [!NOTE], [!TIP],
  // [!IMPORTANT], [!WARNING] o [!CAUTION]. (Hugo 0.132 ya lo hace solo, pero
  // así funciona también con versiones anteriores.)
  const alertTitles = {
    note: "Nota", tip: "Consejo", important: "Importante",
    warning: "Atención", caution: "Cuidado",
  };
  for (const quote of document.querySelectorAll(".prose blockquote")) {
    const first = quote.querySelector(":scope > p:first-child");
    const match = first?.firstChild?.nodeValue?.match(/^\s*\[!(\w+)\]\s*/);
    const type = match?.[1].toLowerCase();
    if (!type || !(type in alertTitles)) continue;
    first.firstChild.nodeValue = first.firstChild.nodeValue.slice(match[0].length);
    if (first.firstChild.nodeValue === "" && first.childNodes[1]?.nodeName === "BR") first.childNodes[1].remove();
    if (!first.textContent.trim()) first.remove();
    const title = document.createElement("p");
    title.className = "alert-title";
    title.textContent = alertTitles[type];
    quote.prepend(title);
    quote.classList.add("alert", `alert-${type}`);
  }

  document
    .querySelector('.tree [aria-current="page"]')
    ?.scrollIntoView({ block: "nearest" });
})();
