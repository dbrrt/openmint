(function () {
  var root = document.documentElement;
  // Set by a server that has the site in a folder: "/sites/name".
  var base = root.getAttribute("data-base") || "";
  function theme() { return root.getAttribute("data-theme") || "light"; }
  function setTheme(next) {
    root.setAttribute("data-theme", next);
    root.classList.toggle("dark", next === "dark");
    root.classList.toggle("light", next !== "dark");
    try { localStorage.setItem("openmint-theme", next); } catch (e) {}
  }
  var menu = document.querySelector("[data-nav-toggle]");
  if (menu) menu.addEventListener("click", function () { document.body.classList.toggle("nav-open"); });
  // Navigation on tablets (a drawer) and phones (a sheet under the navbar) is
  // built from the navbar and the sidebar the first time it opens.
  var panels = {};
  var openPanel = "";
  function copyOf(node) {
    var copy = node.cloneNode(true);
    copy.hidden = false;
    copy.removeAttribute("id");
    copy.querySelectorAll("[id]").forEach(function (child) { child.removeAttribute("id"); });
    return copy;
  }
  function buildPanel(kind) {
    var drawer = kind === "mobile-nav";
    var holder = document.createElement("div");
    holder.innerHTML = drawer ? '<dialog class="nav-panel mobile-nav" data-layout-item="mobile-nav" aria-label="Navigation"></dialog>'
      : '<div class="nav-panel phone-nav" data-layout-item="phone-nav" role="group" aria-label="Navigation"></div>';
    var panel = holder.firstChild;
    var add = function (name, nodes, holder) {
      nodes = Array.prototype.filter.call(nodes, function (node) { return !node.hasAttribute("data-fold"); });
      if (!nodes.length) return null;
      var row = document.createElement("div");
      row.className = name;
      nodes.forEach(function (node) { row.append(copyOf(node)); });
      (holder || panel).append(row);
      return row;
    };
    // A theme may keep these in the navbar or in the sidebar.
    var parts = function (selector) {
      return Array.prototype.filter.call(document.querySelectorAll(selector), function (node) { return !node.closest(".nav-panel"); });
    };
    if (drawer) {
      var head = add("nav-panel-head", document.querySelectorAll(".topbar .brand"));
      var shut = document.createElement("button");
      shut.type = "button";
      shut.className = "icon-btn";
      shut.setAttribute("aria-label", "Close navigation");
      shut.innerHTML = document.querySelector("[data-nav-panel] .nav-close").innerHTML;
      shut.addEventListener("click", closePanel);
      head.append(shut);
      panel.addEventListener("close", closePanel);
      panel.addEventListener("click", function (event) { if (event.target === panel) closePanel(); });
    }
    var body = document.createElement("div");
    body.className = "nav-panel-body";
    panel.append(body);
    add("nav-panel-tabs", document.querySelectorAll(".nav-tabs > *"), body);
    add("nav-panel-switch", parts(".menu.switch"), body);
    add("nav-panel-side", document.querySelectorAll(".sidebar .side-scroll > *"), body);
    var links = add("nav-panel-links", parts(".nav-links > a"), body);
    if (links) links.querySelectorAll("a").forEach(function (link) { link.className = "nav-anchor"; });
    add("nav-panel-foot", parts(".cta[data-layout-item], .menu.language, [data-theme-toggle]"));
    (drawer ? document.body : document.querySelector(".site-header")).append(panel);
    return panel;
  }
  function closePanel() {
    if (!openPanel) return;
    var panel = panels[openPanel];
    document.querySelectorAll("[data-nav-panel]").forEach(function (button) { button.setAttribute("aria-expanded", "false"); });
    document.body.classList.remove("nav-open");
    openPanel = "";
    if (panel.close) panel.close(); else panel.hidden = true;
  }
  function showPanel(kind) {
    var panel = panels[kind] = panels[kind] || buildPanel(kind);
    openPanel = kind;
    document.querySelector("[data-nav-panel='" + kind + "']").setAttribute("aria-expanded", "true");
    document.body.classList.add("nav-open");
    if (panel.showModal) panel.showModal(); else panel.hidden = false;
  }
  document.querySelectorAll("[data-nav-panel]").forEach(function (button) {
    var kind = button.getAttribute("data-nav-panel");
    button.addEventListener("click", function () { if (openPanel) closePanel(); else showPanel(kind); });
    // Turning a tablet or widening the window can hide the button that closes the panel.
    if (window.matchMedia) window.matchMedia(kind === "mobile-nav" ? "(min-width: 752px) and (max-width: 1023px)" : "(max-width: 751px)").addEventListener("change", closePanel);
  });
  // Tabs and navbar links that do not fit move into the menu at the end of their row.
  function foldRow(row, items, more, reserve) {
    var popup = more.querySelector(".menu-popup");
    items = Array.prototype.slice.call(items);
    function fold() {
      if (!row.offsetWidth || !items.length || !items[0].parentElement.getClientRects().length && !items[0].hidden && more.hidden) return;
      items.forEach(function (item) { item.hidden = false; });
      more.hidden = true;
      var style = getComputedStyle(row);
      var room = row.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight) - reserve();
      var gap = parseFloat(getComputedStyle(items[0].parentElement).columnGap) || 0;
      var widths = items.map(function (item) { return item.getBoundingClientRect().width + gap; });
      var sum = widths.reduce(function (a, b) { return a + b; }, 0) - gap;
      if (sum <= room + 1) return;
      more.hidden = false;
      room -= more.offsetWidth + gap;
      popup.textContent = "";
      for (var i = items.length - 1; i >= 0 && sum > room; i--) {
        items[i].hidden = true;
        sum -= widths[i];
        var links = items[i].matches("a") ? [items[i]] : items[i].querySelectorAll(".menu-popup > a");
        Array.prototype.slice.call(links).reverse().forEach(function (link) {
          var copy = copyOf(link);
          copy.className = link.classList.contains("is-active") ? "is-active" : "";
          popup.prepend(copy);
        });
      }
    }
    new ResizeObserver(fold).observe(row);
    if (document.fonts) document.fonts.ready.then(fold);
  }
  if (window.ResizeObserver) {
    var tabRow = document.querySelector(".nav-tabs");
    var moreTabs = tabRow && tabRow.querySelector("[data-fold]");
    if (moreTabs) foldRow(tabRow, tabRow.querySelectorAll(":scope > :not([data-fold])"), moreTabs, function () { return 0; });
    var end = document.querySelector(".navbar-end");
    var moreLinks = end && end.querySelector("[data-fold]");
    if (moreLinks) foldRow(end, end.querySelectorAll(".nav-links > a"), moreLinks, function () {
      return Array.prototype.reduce.call(end.children, function (sum, node) {
        return node.matches(".nav-links, [data-fold]") || !node.offsetWidth ? sum : sum + node.offsetWidth + 8;
      }, 0);
    });
  }
  // A menu near the right edge opens towards the left.
  document.addEventListener("toggle", function (event) {
    var popup = event.target.matches && event.target.matches(".menu[open]") && event.target.querySelector(".menu-popup");
    if (!popup) return;
    popup.classList.remove("at-end");
    popup.classList.toggle("at-end", popup.getBoundingClientRect().right > root.clientWidth - 8);
  }, true);
  // On narrow windows the API examples sit between the endpoint and the fields.
  var rail = document.querySelector(".page > .rail");
  var endpoint = document.querySelector(".prose .endpoint");
  if (rail && endpoint && window.matchMedia) {
    var page = rail.parentElement;
    var narrow = window.matchMedia("(max-width: 1323px)");
    var place = function () { if (narrow.matches) endpoint.after(rail); else page.append(rail); };
    narrow.addEventListener("change", place);
    place();
  }
  function store(key, value) { try { localStorage.setItem(key, value); } catch (e) {} }
  function selectTab(tab) {
    var group = tab.closest("[data-tabs]");
    var id = tab.getAttribute("data-tab");
    group.querySelectorAll(":scope > .tab-bar > [data-tab]").forEach(function (button) {
      var on = button === tab;
      button.classList.toggle("is-active", on);
      button.setAttribute("aria-selected", on ? "true" : "false");
      button.tabIndex = on ? 0 : -1;
    });
    group.querySelectorAll(":scope > [data-panel]").forEach(function (panel) { panel.classList.toggle("is-active", panel.getAttribute("data-panel") === id); });
    var select = group.querySelector(":scope > .code-select select");
    if (select) select.value = id;
  }
  // Tabs and code groups with the same label change together, without moving the page under the reader.
  function syncTabs(tab) {
    var label = tab.getAttribute("data-label");
    var own = tab.closest("[data-tabs]");
    if (own.getAttribute("data-sync") === "false") return selectTab(tab);
    var before = tab.getBoundingClientRect().top;
    selectTab(tab);
    document.querySelectorAll("[data-tabs]:not([data-sync='false'])").forEach(function (group) {
      if (group === own) return;
      var match = Array.prototype.find.call(group.querySelectorAll(":scope > .tab-bar > [data-tab]"), function (button) { return button.getAttribute("data-label") === label; });
      if (match) selectTab(match);
    });
    var moved = tab.getBoundingClientRect().top - before;
    if (moved && !tab.closest(".is-dropdown")) window.scrollBy({ top: moved, behavior: "instant" });
    store("openmint-tab", label);
  }
  try {
    var kept = localStorage.getItem("openmint-tab");
    if (kept) document.querySelectorAll("[data-tabs]:not([data-sync='false']) > .tab-bar > [data-tab]").forEach(function (button) { if (button.getAttribute("data-label") === kept) selectTab(button); });
  } catch (e) {}
  document.querySelectorAll(".code-select select").forEach(function (select) {
    select.addEventListener("change", function () {
      syncTabs(select.closest("[data-tabs]").querySelector(":scope > .tab-bar > [data-tab='" + select.value + "']"));
    });
  });
  // The address bar can open an accordion, a tab, or anything inside them.
  function openHash() {
    var id = "";
    try { id = decodeURIComponent(location.hash.slice(1)); } catch (e) {}
    if (!id) return;
    var tab = Array.prototype.find.call(document.querySelectorAll(".tab-bar > [data-hash]"), function (button) { return button.getAttribute("data-hash") === id; });
    if (tab) selectTab(tab);
    var node = document.getElementById(id) || tab;
    if (!node) return;
    for (var at = node; at; at = at.parentElement) {
      if (at.tagName === "DETAILS" && !at.closest(".sidebar")) at.open = true;
      if (at.matches && at.matches("[data-panel]:not(.is-active)")) selectTab(at.parentElement.querySelector(":scope > .tab-bar > [data-tab='" + at.getAttribute("data-panel") + "']"));
    }
    node.scrollIntoView();
  }
  window.addEventListener("hashchange", openHash);
  openHash();
  document.querySelectorAll(".accordion[id]").forEach(function (item) {
    item.addEventListener("toggle", function () {
      var hash = "#" + item.id;
      if (item.open && location.hash !== hash) history.replaceState(null, "", hash);
      else if (!item.open && location.hash === hash) history.replaceState(null, "", location.pathname + location.search);
    });
  });
  // Small images are icons; opening them larger shows nothing new.
  document.querySelectorAll(".image[data-zoomable] > img").forEach(function (img) {
    function ready() {
      if (img.clientWidth <= 64 && img.offsetParent) return;
      img.tabIndex = 0;
      img.setAttribute("role", "button");
      img.setAttribute("aria-label", "Enlarge image" + (img.alt ? ": " + img.alt : ""));
      img.addEventListener("keydown", function (event) { if (event.key === "Enter" || event.key === " ") { event.preventDefault(); img.click(); } });
      img.addEventListener("click", function () {
        var box = document.createElement("dialog");
        box.className = "lightbox";
        box.setAttribute("aria-label", img.alt || "Image");
        var copy = document.createElement("img");
        copy.src = img.currentSrc || img.src;
        copy.alt = img.alt;
        box.append(copy);
        box.addEventListener("click", function () { box.close(); });
        box.addEventListener("close", function () { box.remove(); });
        document.body.append(box);
        box.showModal();
      });
    }
    if (img.complete) ready(); else img.addEventListener("load", ready, { once: true });
  });
  // Silent loops play while at least half of them is on screen.
  var still = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  document.querySelectorAll("[data-component-item='video-loop'] > video").forEach(function (video) {
    var button = video.parentElement.querySelector("[data-video-toggle]");
    var stopped = still;
    var seen = false;
    function update() {
      if (seen && !stopped) video.play().catch(function () {}); else video.pause();
      button.classList.toggle("is-paused", stopped);
      button.setAttribute("aria-label", stopped ? "Play video" : "Pause video");
    }
    button.addEventListener("click", function () { stopped = !stopped; update(); });
    new IntersectionObserver(function (entries) { seen = entries[entries.length - 1].intersectionRatio >= 0.5; update(); }, { threshold: [0, 0.5] }).observe(video);
    update();
  });
  function pngOf(img) {
    return new Promise(function (resolve, reject) {
      var canvas = document.createElement("canvas");
      canvas.width = img.naturalWidth; canvas.height = img.naturalHeight;
      canvas.getContext("2d").drawImage(img, 0, 0);
      canvas.toBlob(function (blob) { if (blob) resolve(blob); else reject(new Error("no image data")); }, "image/png");
    });
  }
  function copied(button, text, label) {
    navigator.clipboard.writeText(text).then(function () {
      var slot = button.querySelector("[data-copy-label]");
      button.classList.add("is-done");
      if (slot) slot.textContent = "Copied";
      setTimeout(function () { button.classList.remove("is-done"); if (slot) slot.textContent = label; }, 1200);
    });
  }
  document.addEventListener("click", function (event) {
    var tab = event.target.closest("[data-tab]");
    if (tab) syncTabs(tab);
    if (event.target.closest("[data-theme-toggle]")) setTheme(theme() === "dark" ? "light" : "dark");
    if (event.target.closest(".nav-panel a[href]")) closePanel();
    document.querySelectorAll(".menu[open]").forEach(function (menu) {
      if (!menu.contains(event.target) || event.target.closest(".menu-popup > a, .menu-popup > button")) menu.open = false;
    });
    var ask = event.target.closest("[data-ask]");
    if (ask) ask.href = ask.getAttribute("href").split("=")[0] + "=" + encodeURIComponent("Read " + location.href.split("#")[0] + " and help me with questions about it.");
    var embed = event.target.closest(".embed[href]");
    if (embed && !event.metaKey && !event.ctrlKey) {
      event.preventDefault();
      var player = document.createElement("iframe");
      var address = new URL(embed.href);
      address.searchParams.set("autoplay", "1");
      player.src = address.href;
      player.title = embed.getAttribute("data-title") || "Video";
      player.allow = "autoplay; encrypted-media; fullscreen; picture-in-picture";
      player.allowFullscreen = true;
      var holder = document.createElement("div");
      holder.className = "embed";
      holder.setAttribute("data-component-item", "video-embed");
      holder.append(player);
      embed.replaceWith(holder);
      player.focus();
    }
    var imageAction = event.target.closest("[data-image-action]");
    if (imageAction) {
      var picture = imageAction.closest(".image").querySelector("img");
      if (imageAction.getAttribute("data-image-action") === "copy") navigator.clipboard.write([new ClipboardItem({ "image/png": pngOf(picture) })]).catch(function () {});
      else {
        var save = document.createElement("a");
        save.href = picture.currentSrc || picture.src;
        save.download = "";
        save.click();
      }
    }
    var more = event.target.closest(".prompt-more");
    if (more) {
      var shut = more.closest(".prompt").classList.toggle("is-clamped");
      more.setAttribute("aria-expanded", shut ? "false" : "true");
      more.querySelector("span:last-child").textContent = shut ? "Show all" : "Show less";
    }
    var zoom = event.target.closest("[data-zoom]");
    if (zoom) {
      var diagram = zoom.closest(".diagram");
      var kind = zoom.getAttribute("data-zoom");
      if (kind === "full") { if (document.fullscreenElement) document.exitFullscreen(); else if (diagram.requestFullscreen) diagram.requestFullscreen(); }
      else {
        var scale = (parseFloat(diagram.style.getPropertyValue("--zoom")) || 1) * (kind === "in" ? 1.25 : 0.8);
        diagram.style.setProperty("--zoom", Math.min(4, Math.max(0.4, scale)).toFixed(3));
      }
    }
    if (event.target.closest("[data-try]")) document.querySelector("dialog.play").showModal();
    var dialog = event.target.closest("dialog.play");
    if (dialog && (event.target === dialog || event.target.closest("[data-close]"))) dialog.close();
    var plain = event.target.closest("[data-copy-text]");
    if (plain) {
      navigator.clipboard.writeText(plain.getAttribute("data-copy-text") || "");
    }
    var grow = event.target.closest(".code-expand");
    if (grow) {
      var figure = grow.closest(".code");
      var open = figure.classList.toggle("is-expanded");
      grow.textContent = open ? "Collapse" : "Expand";
    }
    var copy = event.target.closest("[data-copy]");
    if (copy) {
      var node = document.getElementById(copy.getAttribute("data-copy"));
      if (!node) return;
      copied(copy, node.textContent || "", (copy.querySelector("[data-copy-label]") || {}).textContent || "");
    }
    var copyPage = event.target.closest("[data-copy-page]");
    if (copyPage) {
      var article = document.querySelector("[data-layout-item='article']");
      var fallback = article ? article.innerText : "";
      var source = copyPage.getAttribute("data-markdown");
      if (!source) copied(copyPage, fallback, "Copy page");
      else fetch(source).then(function (r) { return r.ok ? r.text() : fallback; }).catch(function () { return fallback; }).then(function (text) { copied(copyPage, text, "Copy page"); });
    }
    var dismiss = event.target.closest("[data-dismiss]");
    if (dismiss) {
      var banner = dismiss.closest(".banner");
      if (banner) banner.remove();
      root.setAttribute("data-banner-state", "hidden");
      try { localStorage.setItem("openmint-banner", banner ? banner.getAttribute("data-banner") : ""); } catch (e) {}
    }
  });
  document.querySelectorAll(".banner[data-banner]").forEach(function (banner) {
    try {
      if (localStorage.getItem("openmint-banner") === banner.getAttribute("data-banner")) {
        banner.remove();
        root.setAttribute("data-banner-state", "hidden");
      }
    } catch (e) {}
  });
  // A banner that wraps is taller than one line; everything sticky sits below it.
  var strip = document.querySelector(".banner");
  if (strip && window.ResizeObserver) new ResizeObserver(function () {
    if (strip.isConnected) root.style.setProperty("--banner-size", strip.offsetHeight + "px");
  }).observe(strip);
  var backdrop = document.querySelector("[data-search]");
  var input = backdrop && backdrop.querySelector("input");
  var results = backdrop && backdrop.querySelector(".search-results");
  var index = null;
  var active = 0;
  var spin = backdrop && backdrop.querySelector(".search-spin");
  var fileIcon = '<span class="ico"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M14.5 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V7.5L14.5 2z"/><polyline points="14 2 14 8 20 8"/></svg></span>';
  var hashIcon = '<span class="ico"><svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="4" x2="20" y1="9" y2="9"/><line x1="4" x2="20" y1="15" y2="15"/><line x1="10" x2="8" y1="3" y2="21"/><line x1="16" x2="14" y1="3" y2="21"/></svg></span>';
  function escapeHtml(text) {
    return String(text || "").replace(/[&<>"']/g, function (ch) {
      return ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[ch];
    });
  }
  function highlight(text, words) {
    var safe = escapeHtml(text);
    words.forEach(function (word) {
      if (!word) return;
      var re = new RegExp("(" + word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + ")", "ig");
      safe = safe.replace(re, "<mark>$1</mark>");
    });
    return safe;
  }
  function loadIndex() {
    return fetch(base + "/search.json").then(function (r) { return r.json(); }).then(function (all) {
      if (base) all.forEach(function (item) { item.h = base + item.h; });
      return all;
    });
  }
  function resultLink() {
    var holder = document.createElement("div");
    holder.innerHTML = '<a data-layout-item="search-result"></a>';
    return holder.firstChild;
  }
  // Results stay in the reader's language. Title matches come first, then
  // headings and exact phrases, then the rest; `boost` counts inside a group.
  function findHits(all, q) {
    q = q.trim().toLowerCase();
    var words = q.split(/\s+/).filter(Boolean);
    var hits = all.filter(function (item) {
      if (item.language && item.language !== root.lang) return false;
      var hay = (item.t + " " + item.d + " " + (item.g || "") + " " + (item.w || "") + " " + (item.x || "")).toLowerCase();
      return words.every(function (word) { return hay.indexOf(word) !== -1; });
    });
    function has(text, part) { return (text || "").toLowerCase().indexOf(part) !== -1; }
    if (words.length) hits = hits.map(function (item) {
      var title = has(item.t, q);
      var group = title && item.k !== "heading" ? 0 : title || has(item.d, q) || has(item.x, q) ? 1 : 2;
      var score = words.reduce(function (sum, word) {
        return sum + (has(item.t, word) ? 5 : 0) + (has(item.w, word) ? 3 : 0) + (has(item.d, word) ? 2 : 0) +
          Math.min((item.x || "").toLowerCase().split(word).length - 1, 5) / 2;
      }, 0);
      return { item: item, group: group, score: score * (item.b || 1) };
    }).sort(function (a, b) { return a.group - b.group || b.score - a.score; }).map(function (entry) { return entry.item; });
    return { words: words, hits: hits };
  }
  // One line of the page around the first word found.
  function snippet(item, words) {
    var text = item.x || "";
    var low = text.toLowerCase();
    var inside = words.some(function (word) { return item.d.toLowerCase().indexOf(word) !== -1; });
    var at = words.reduce(function (best, word) { var i = low.indexOf(word); return i !== -1 && (best === -1 || i < best) ? i : best; }, -1);
    if (inside || at === -1) return item.d;
    var from = at > 60 ? text.indexOf(" ", at - 60) + 1 : 0;
    var to = text.length > from + 180 ? text.lastIndexOf(" ", from + 180) : text.length;
    if (to <= at) to = Math.min(text.length, at + 60);
    return (from ? "\u2026" : "") + text.slice(from, to) + (to < text.length ? "\u2026" : "");
  }
  function openSearch() {
    if (!backdrop) return;
    backdrop.classList.add("open");
    input.focus();
    if (!index) {
      if (spin) spin.hidden = false;
      loadIndex().then(function (data) {
        index = data;
        if (spin) spin.hidden = true;
        renderSearch();
      });
    } else renderSearch();
  }
  function closeSearch() { if (backdrop) backdrop.classList.remove("open"); }
  function renderSearch() {
    if (!index || !results) return;
    var q = input.value.trim();
    var found = findHits(index, q);
    var words = found.words;
    var hits = (q ? found.hits : found.hits.filter(function (item) { return item.k !== "heading"; })).slice(0, 6);
    active = 0;
    results.innerHTML = hits.length ? "" : '<div class="search-empty">No matching pages.</div>';
    hits.forEach(function (hit, i) {
      var a = resultLink();
      a.className = "search-hit" + (i === 0 ? " is-active" : "");
      a.href = hit.h;
      a.setAttribute("data-component-item", "command-item");
      a.setAttribute("role", "option");
      a.innerHTML = (hit.k === "heading" ? hashIcon : fileIcon) +
        '<span><strong data-component-item="command-item-text"></strong><small data-component-item="command-item-path"></small></span>';
      a.querySelector("strong").innerHTML = highlight(hit.t, words);
      a.querySelector("small").textContent = hit.g || hit.d;
      results.appendChild(a);
    });
    if (q && found.hits.length > hits.length && root.getAttribute("data-theme-version") !== "1") {
      var all = document.createElement("a");
      all.className = "search-hit search-all";
      all.href = base + "/search/?q=" + encodeURIComponent(q);
      all.setAttribute("data-component-item", "command-item");
      all.setAttribute("role", "option");
      all.innerHTML = "<span><strong></strong></span>";
      all.querySelector("strong").textContent = "See all " + found.hits.length + " results for \u201c" + q + "\u201d";
      results.appendChild(all);
    }
  }
  if (input) input.addEventListener("input", renderSearch);
  if (results) results.addEventListener("mousemove", function (event) {
    var hit = event.target.closest(".search-hit");
    if (!hit) return;
    var hits = results.querySelectorAll(".search-hit");
    hits.forEach(function (node, i) {
      var on = node === hit;
      node.classList.toggle("is-active", on);
      if (on) active = i;
    });
  });
  document.querySelectorAll("[data-search-open]").forEach(function (button) { button.addEventListener("click", openSearch); });
  if (backdrop) backdrop.addEventListener("click", function (event) { if (event.target === backdrop) closeSearch(); });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape") {
      var opened = document.querySelector(".menu[open]");
      if (opened) { opened.open = false; opened.querySelector("summary").focus(); event.preventDefault(); }
      else if (openPanel) closePanel();
    }
    if ((event.metaKey || event.ctrlKey) && event.key.toLowerCase() === "k") { event.preventDefault(); openSearch(); }
    if (event.key === "/" && document.activeElement && document.activeElement.tagName !== "INPUT" && document.activeElement.tagName !== "TEXTAREA") {
      event.preventDefault(); openSearch();
    }
    if (!backdrop || !backdrop.classList.contains("open")) return;
    var hits = results.querySelectorAll(".search-hit");
    if (event.key === "Escape") closeSearch();
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault();
      if (!hits.length) return;
      active = (active + (event.key === "ArrowDown" ? 1 : hits.length - 1)) % hits.length;
      hits.forEach(function (hit, i) { hit.classList.toggle("is-active", i === active); });
      if (hits[active]) hits[active].scrollIntoView({ block: "nearest" });
    }
    if (event.key === "Enter" && hits[active]) { location.href = hits[active].href; }
  });
  // `/search?q=`: ten results a page, fifty at most, narrowed by the filters.
  var searchPage = document.querySelector("[data-layout-item='search-page']");
  if (searchPage) loadIndex().then(function (all) {
    var field = searchPage.querySelector("input");
    var filters = [["product", "Product"], ["version", "Version"], ["tab", "Section"]];
    var state = new URLSearchParams(location.search);
    var shown = 1;
    field.value = state.get("q") || "";
    function options(name, items) {
      var out = [];
      items.forEach(function (item) { if (item[name] && out.indexOf(item[name]) === -1) out.push(item[name]); });
      return out;
    }
    function draw() {
      var q = field.value.trim();
      var pool = all;
      var bar = searchPage.querySelector(".search-filters");
      bar.textContent = "";
      filters.forEach(function (filter) {
        var name = filter[0];
        var choices = options(name, pool);
        if (choices.indexOf(state.get(name)) === -1) state.delete(name);
        if (choices.length > 1) {
          var box = document.createElement("details");
          box.className = "menu";
          box.innerHTML = '<summary class="filter-btn" data-layout-item="search-filter"><span></span></summary><div class="menu-popup" data-layout-item="search-filter-popup" data-component-item="menu-popup"></div>';
          box.querySelector("summary span").textContent = filter[1] + ": " + (state.get(name) || "All");
          [""].concat(choices).forEach(function (choice) {
            var button = document.createElement("button");
            button.type = "button";
            button.textContent = choice || "All";
            button.className = choice === (state.get(name) || "") ? "is-active" : "";
            button.addEventListener("click", function () {
              if (choice) state.set(name, choice); else state.delete(name);
              if (name === "product") { state.delete("version"); state.delete("tab"); }
              shown = 1;
              draw();
            });
            box.querySelector(".menu-popup").append(button);
          });
          bar.append(box);
        }
        if (state.get(name)) pool = pool.filter(function (item) { return item[name] === state.get(name); });
      });
      var found = findHits(pool, q);
      var hits = q ? found.hits.slice(0, 50) : [];
      var list = searchPage.querySelector(".search-list");
      list.textContent = "";
      hits.slice((shown - 1) * 10, shown * 10).forEach(function (hit) {
        var a = resultLink();
        a.href = hit.h;
        a.innerHTML = "<strong></strong><small></small><span></span>";
        a.querySelector("strong").innerHTML = highlight(hit.t, found.words);
        a.querySelector("small").textContent = hit.g || "";
        a.querySelector("span").innerHTML = highlight(hit.k === "heading" ? "" : snippet(hit, found.words), found.words);
        list.append(a);
      });
      searchPage.querySelector(".search-count").textContent = !q ? "" : hits.length ? hits.length + (hits.length === 1 ? " result" : " results") : "No matching pages.";
      var pages = searchPage.querySelector(".search-pages");
      pages.textContent = "";
      for (var n = 1; hits.length > 10 && (n - 1) * 10 < hits.length; n++) (function (n) {
        var button = document.createElement("button");
        button.type = "button";
        button.textContent = n;
        if (n === shown) button.setAttribute("aria-current", "page");
        button.addEventListener("click", function () { shown = n; draw(); window.scrollTo(0, 0); });
        pages.append(button);
      })(n);
      if (q) state.set("q", q); else state.delete("q");
      history.replaceState(null, "", location.pathname + (String(state) ? "?" + state : ""));
    }
    field.addEventListener("input", function () { shown = 1; draw(); });
    searchPage.querySelector("form").addEventListener("submit", function (event) { event.preventDefault(); });
    draw();
    if (!field.value) field.focus();
  });
  // The 404 page suggests the pages closest to the address that failed.
  var suggestions = document.querySelector("[data-layout-item='not-found-suggestions']");
  if (suggestions) {
    var wanted = "";
    try { wanted = decodeURIComponent(location.pathname); } catch (e) {}
    wanted = wanted.replace(/\.[a-z]+$/i, "").replace(/[^\p{L}\p{N}]+/gu, " ").trim();
    if (wanted) {
      var button = document.querySelector("[data-search-words]");
      button.hidden = false;
      button.href = base + "/search/?q=" + encodeURIComponent(wanted);
      button.textContent = "Search for \u201c" + wanted + "\u201d";
      loadIndex().then(function (all) {
        var words = wanted.toLowerCase().split(" ").filter(function (word) { return word.length > 2; });
        var close = all.filter(function (item) { return item.k !== "heading"; }).map(function (item) {
          var name = (item.t + " " + item.h).toLowerCase();
          var rest = (item.d + " " + (item.g || "")).toLowerCase();
          return { item: item, score: words.reduce(function (sum, word) { return sum + (name.indexOf(word) !== -1 ? 3 : rest.indexOf(word) !== -1 ? 1 : 0); }, 0) };
        }).filter(function (entry) { return entry.score; }).sort(function (a, b) { return b.score - a.score; }).slice(0, 3);
        // Fewer matches than three leave the first pages of the site in the rest of the list.
        close.reverse().forEach(function (entry) {
          Array.prototype.forEach.call(suggestions.querySelectorAll("a"), function (link) { if (link.getAttribute("href") === entry.item.h) link.parentElement.remove(); });
          var row = document.createElement("li");
          var link = document.createElement("a");
          link.href = entry.item.h;
          link.textContent = (entry.item.g ? entry.item.g.split(" \u203a ").join(" / ") + " / " : "") + entry.item.t;
          row.append(link);
          suggestions.prepend(row);
        });
        while (suggestions.children.length > 3) suggestions.lastElementChild.remove();
      });
    }
  }
  var heads = document.querySelectorAll(".prose h2, .prose h3, .api h2");
  var tocLinks = document.querySelectorAll(".toc a");
  if (tocLinks.length) tocLinks[0].classList.add("is-active");
  if (heads.length && tocLinks.length) {
    // The current section is the last one whose heading has passed the header.
    var queued = false;
    var spy = function () {
      queued = false;
      var bar = document.querySelector(".topbar");
      var length = root.scrollHeight - window.innerHeight;
      root.style.setProperty("--read", length > 0 ? Math.min(100, Math.round(window.scrollY / length * 100)) : 100);
      var line = (bar ? bar.getBoundingClientRect().bottom : 0) + 60;
      var current = heads[0].id;
      heads.forEach(function (head) { if (head.id && head.getBoundingClientRect().top <= line) current = head.id; });
      if (window.scrollY > 0 && window.innerHeight + window.scrollY >= root.scrollHeight - 2) current = heads[heads.length - 1].id;
      tocLinks.forEach(function (link) { link.classList.toggle("is-active", link.getAttribute("href") === "#" + current); });
    };
    window.addEventListener("scroll", function () { if (!queued) { queued = true; requestAnimationFrame(spy); } }, { passive: true });
    spy();
  }
  if (/Mac|iPhone|iPad/.test(navigator.platform || "")) document.querySelectorAll("[data-search-key]").forEach(function (key) { key.textContent = "⌘ + K"; });
  document.querySelectorAll(".tab-bar[role='tablist']").forEach(function (bar) {
    bar.addEventListener("keydown", function (event) {
      var tabs = Array.prototype.slice.call(bar.querySelectorAll(":scope > [data-tab]"));
      var at = tabs.indexOf(document.activeElement);
      var to = { ArrowRight: at + 1, ArrowLeft: at - 1, Home: 0, End: tabs.length - 1 }[event.key];
      if (at < 0 || to === undefined) return;
      event.preventDefault();
      var next = tabs[(to + tabs.length) % tabs.length];
      syncTabs(next);
      next.focus();
    });
  });
  document.querySelectorAll(".tree").forEach(function (tree) {
    tree.addEventListener("keydown", function (event) {
      var rows = Array.prototype.filter.call(tree.querySelectorAll(".tree-row"), function (row) { return row.offsetParent; });
      var at = rows.indexOf(document.activeElement);
      if (at < 0) return;
      var folder = rows[at].tagName === "SUMMARY" ? rows[at].parentElement : null;
      var to = null;
      if (event.key === "ArrowDown") to = at + 1;
      else if (event.key === "ArrowUp") to = at - 1;
      else if (event.key === "Home") to = 0;
      else if (event.key === "End") to = rows.length - 1;
      else if (event.key === "ArrowRight" && folder) { if (folder.open) to = at + 1; else folder.open = true; }
      else if (event.key === "ArrowLeft") {
        if (folder && folder.open) folder.open = false;
        else { var up = rows[at].closest("ul").closest("li"); if (up) to = rows.indexOf(up.querySelector(".tree-row")); }
      }
      else if (event.key === "*") tree.querySelectorAll("details").forEach(function (item) { item.open = true; });
      else if (event.key.length === 1 && event.key !== " ") {
        for (var i = 1; i <= rows.length; i++) {
          var row = rows[(at + i) % rows.length];
          if (row.textContent.trim().toLowerCase().indexOf(event.key.toLowerCase()) === 0) { to = (at + i) % rows.length; break; }
        }
        if (to === null) return;
      }
      else return;
      event.preventDefault();
      if (to !== null && rows[to]) rows[to].focus();
    });
  });
  document.querySelectorAll(".prompt").forEach(function (prompt) {
    var body = prompt.querySelector(".prompt-body");
    // Four 26px lines and the padding.
    if (prompt.querySelector(".prompt-more") && body.scrollHeight > 126) prompt.classList.add("is-clamped", "can-expand");
  });
  document.querySelectorAll("[data-statuses]").forEach(function (section) {
    var select = section.querySelector("select");
    select.addEventListener("change", function () {
      section.querySelectorAll(".status-panel").forEach(function (panel) { panel.classList.toggle("is-active", panel.getAttribute("data-status") === select.value); });
      var tab = Array.prototype.find.call(document.querySelectorAll("[data-example='response'] [data-tab]"), function (button) { return button.getAttribute("data-label") === select.value; });
      if (tab) selectTab(tab);
    });
  });
  // Every changelog has pages; only the first one on a page has the toolbar.
  document.querySelectorAll(".changelog").forEach(function (log) {
    var tools = log.querySelector("[data-changelog-tools]");
    var status = log.querySelector("[data-changelog-status]");
    var items = Array.prototype.slice.call(log.querySelectorAll(":scope > .update"));
    var size = parseInt(log.getAttribute("data-per-page"), 10) || 50;
    var all = log.getAttribute("data-tag-match") === "all";
    var page = 0;
    var pager = null;
    if (items.length > size) {
      pager = document.createElement("nav");
      pager.className = "log-pager";
      pager.setAttribute("aria-label", "Changelog pages");
      pager.innerHTML = '<button type="button" class="btn">Newer</button><span></span><button type="button" class="btn">Older</button>';
      pager.addEventListener("click", function (event) {
        var button = event.target.closest("button");
        if (!button) return;
        page += button === pager.lastChild ? 1 : -1;
        apply();
        log.scrollIntoView();
      });
      items[items.length - 1].after(pager);
    }
    function field(selector) { return tools ? Array.prototype.slice.call(tools.querySelectorAll(selector)) : []; }
    function chosen(name) { return field("input[name='" + name + "']:checked").map(function (box) { return box.value; }).filter(Boolean); }
    function matching() {
      var search = field("input[type='search']")[0];
      var words = search ? search.value.trim().toLowerCase().split(/\s+/).filter(Boolean) : [];
      var tags = chosen("tag"), versions = chosen("version"), month = chosen("month")[0];
      return items.filter(function (item) {
        var text = item.textContent.toLowerCase();
        var own = item.getAttribute("data-tags");
        var has = function (tag) { return own.indexOf("|" + tag + "|") !== -1; };
        if (!words.every(function (word) { return text.indexOf(word) !== -1; })) return false;
        // With "any", updates without tags stay in the list.
        if (tags.length && !(all ? tags.every(has) : !own || tags.some(has))) return false;
        if (versions.length && versions.indexOf(item.getAttribute("data-version")) === -1) return false;
        return !month || item.getAttribute("data-month") === month;
      });
    }
    function apply() {
      var found = matching();
      var pages = Math.max(1, Math.ceil(found.length / size));
      page = Math.min(Math.max(page, 0), pages - 1);
      var shown = found.slice(page * size, (page + 1) * size);
      items.forEach(function (item) { item.hidden = shown.indexOf(item) === -1; });
      if (status) status.textContent = "Showing " + shown.length + " of " + (pages > 1 ? found.length : items.length) + (pages > 1 && found.length < items.length ? " matching updates" : " updates");
      if (!pager) return;
      pager.hidden = pages === 1;
      pager.firstChild.disabled = page === 0;
      pager.lastChild.disabled = page === pages - 1;
      pager.children[1].textContent = "Page " + (page + 1) + " of " + pages;
    }
    function keepAddress() {
      var query = new URLSearchParams(location.search);
      var tags = chosen("tag"), month = chosen("month")[0];
      if (tags.length) query.set("tags", tags.join(",")); else query.delete("tags");
      if (month) query.set("month", month); else query.delete("month");
      // Commas stay readable, as authors write these links by hand.
      var text = query.toString().replace(/%2C/g, ",");
      history.replaceState(null, "", location.pathname + (text ? "?" + text : "") + location.hash);
    }
    // An update on another page of the list has to be shown before it can be scrolled to.
    function reveal(id) {
      var target = id && document.getElementById(id);
      var item = target && target.closest(".update");
      if (!item || items.indexOf(item) === -1 || !item.hidden) return;
      var at = matching().indexOf(item);
      if (at === -1) {
        field("input[type='search']").forEach(function (input) { input.value = ""; });
        field("input[type='checkbox']").forEach(function (box) { box.checked = false; });
        field("input[type='radio']").forEach(function (box) { box.checked = !box.value; });
        keepAddress();
        at = items.indexOf(item);
      }
      page = Math.floor(at / size);
      apply();
      target.scrollIntoView();
    }
    function fromHash() {
      var id = "";
      try { id = decodeURIComponent(location.hash.slice(1)); } catch (e) {}
      reveal(id);
    }
    if (tools) {
      var query = new URLSearchParams(location.search);
      var tags = (query.get("tags") || "").split(",");
      field("input[name='tag']").forEach(function (box) { box.checked = tags.indexOf(box.value) !== -1; });
      field("input[name='month']").forEach(function (box) { if (box.value === (query.get("month") || "")) box.checked = true; });
      tools.hidden = false;
      tools.addEventListener("input", function (event) {
        if (event.target.tagName === "SELECT") {
          var id = event.target.value;
          event.target.value = "";
          if (!id) return;
          history.replaceState(null, "", "#" + encodeURIComponent(id));
          reveal(id);
          document.getElementById(id).scrollIntoView();
          return;
        }
        page = 0;
        apply();
        keepAddress();
      });
    }
    apply();
    fromHash();
    window.addEventListener("hashchange", fromHash);
  });
  // The body is edited as JSON, also when the API takes a form.
  function asForm(type, text) {
    var multipart = type.indexOf("multipart/") === 0;
    if (!multipart && type.indexOf("application/x-www-form-urlencoded") !== 0) return null;
    try {
      var fields = JSON.parse(text);
      var out = multipart ? new FormData() : new URLSearchParams();
      Object.keys(fields).forEach(function (name) { out.append(name, typeof fields[name] === "string" ? fields[name] : JSON.stringify(fields[name])); });
      return out;
    } catch (err) { return null; }
  }
  document.querySelectorAll("[data-playground]").forEach(function (form) {
    form.addEventListener("submit", function (event) {
      event.preventDefault();
      var data = new FormData(form);
      var path = form.getAttribute("data-path") || "/";
      var qs = new URLSearchParams();
      var headers = { accept: "application/json" };
      var body = null;
      data.forEach(function (value, key) {
        if (!value) return;
        if (key.indexOf("path:") === 0) path = path.replace("{" + key.slice(5) + "}", encodeURIComponent(value));
        else if (key.indexOf("query:") === 0) qs.set(key.slice(6), value);
        else if (key === "body") {
          var type = form.querySelector("[name=body]").getAttribute("data-type") || "application/json";
          body = asForm(type, value) || value;
          // The browser adds the boundary of a multipart body itself.
          if (!(body instanceof FormData)) headers["content-type"] = type;
        }
        else if (key.indexOf("header:") === 0) headers[key.slice(7)] = value;
      });
      var server = form.getAttribute("data-server") || "";
      var url = server.replace(/\/$/, "") + path + (qs.toString() ? "?" + qs.toString() : "");
      var out = form.querySelector(".play-out");
      out.textContent = "Sending…";
      var method = form.getAttribute("data-method") || "GET";
      fetch(url, { method: method, headers: headers, body: body && method !== "GET" && method !== "HEAD" ? body : undefined })
        .then(function (res) { return res.text().then(function (text) { return res.status + " " + res.statusText + "\n\n" + text; }); })
        .then(function (text) { out.textContent = text; })
        .catch(function (err) { out.textContent = "The browser could not reach " + url + ".\n" + err; });
    });
  });
  // For the author's own scripts. Every page is a full load, so they run again
  // on each one and `mintlify:navigate` has nothing to announce.
  var api = window.mintlify = window.mintlify || {};
  api.navigate = function (path, options) {
    if (base && /^\/(?!\/)/.test(path) && path.indexOf(base + "/") !== 0) path = base + path;
    if (options && options.replace) location.replace(path);
    else location.assign(path);
  };
  function unsupported() { console.warn("OpenMint fills server variables from the API file; they cannot be set by a script."); }
  api.api = { playground: { setServerVariables: unsupported, clearServerVariables: unsupported } };
  if (window.__OPENMINT_DEV) {
    var seen = null;
    setInterval(function () {
      fetch("/__openmint/version", { cache: "no-store" }).then(function (r) { return r.text(); }).then(function (text) {
        if (seen === null) seen = text;
        else if (seen !== text) location.reload();
      }).catch(function () {});
    }, 800);
  }
})();
