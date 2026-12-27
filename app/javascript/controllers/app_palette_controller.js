import { Controller } from "@hotwired/stimulus"

// App-wide command palette and keyboard shortcuts (layouts/_app_palette.html.erb).
//
// Replaces the third-party command-pal popup, whose hard-coded hotkeys collided with the
// browser's own (Ctrl+S save, Ctrl+A select all, Ctrl+D bookmark, Ctrl+L address bar,
// Ctrl+U view source, Ctrl+Shift+R hard reload, Ctrl+1 first tab...), which only fund
// managers got, and whose list drifted from the sidebar.
//
//   Ctrl/⌘+K   open the palette            ?        keyboard shortcuts
//   Ctrl+Space also opens it (the old palette's key, kept for people used to it; on
//              systems where it switches input language the OS gets it first)
//   g then x   go to a section (see GO_TO)  /        find in the sidebar menu
//   Alt+T / N / E  quick-add a task / note / event to this page's record (QUICK_CAPTURE_KEYS) - Ctrl+T can't be used:
//              every browser keeps it for "new tab" and never passes it to the page
//   Alt+D      quick-add a document, on a page with a record that holds documents
//   q          open / close the Quick view sidebar of this page's record
//   s          open the Support Assistant, where this user has it (any page; add-support-assistant H36)
//
// Entries are read from the page, so they inherit its permissions and translations:
//   * On this page  - <script type="application/json" data-page-actions> blocks
//                     (ApplicationHelper#page_actions) plus generic record/list actions
//   * Go to         - the sidebar's links (#sidebarnav)
//   (No Favorites group: the topbar's Favorites menu is always one click away.)
//   * Recent        - record pages this user opened, kept in localStorage per user
//   * General       - notifications, uploads, theme, shortcuts, log out
//
// Labels typed by users (record names, page action labels) are only ever set with textContent.

// "g" sequences. Each resolves to a sidebar link with that path, so a section the user
// can't see in the sidebar has no shortcut either. `always` entries need no sidebar link.
export const GO_TO = [
  { key: "h", path: "/entities/dashboard" },
  { key: "f", path: "/funds" },
  { key: "s", path: "/investors" },
  { key: "d", path: "/documents" },
  { key: "t", path: "/tasks" },
  { key: "a", path: "/approvals" },
  { key: "e", path: "/events" },
  { key: "k", path: "/investor_kycs" },
  { key: "r", path: "/reports" },
  { key: "o", path: "/investment_opportunities" },
  { key: "n", path: "/notifications", always: true },
]

// List pages that have a report category (carried over from the old palette)
const REPORT_CATEGORIES = {
  account_entries: "Account Entries",
  capital_commitments: "Commitments",
  capital_remittances: "Remittances",
  kpis: "Kpis",
  investor_kycs: "KYCs",
  portfolio_investments: "Portfolio Investments",
  aggregate_portfolio_investments: "Aggregate Portfolio Investments",
  capital_distributions: "Distributions",
}

// Alt + these keys open the Quick Capture popup on a tab (openspec/changes/
// quick-capture-notes-tasks-events, design.md D1/D7).
// The URL comes from the breadcrumb Quick menu (layouts/_quick_menu), which knows this page's record.
// By physical key (event.code), like Jarvis's Alt+J: on a Mac, Option+N / Option+E give an accent, not the letter.
export const QUICK_CAPTURE_KEYS = { KeyT: "task", KeyN: "note", KeyE: "event", KeyD: "document" }

const RECENT_MAX = 8
const SEQUENCE_TIMEOUT_MS = 1500

export default class extends Controller {
  static targets = ["modal", "input", "results", "help", "modKey"]
  static values = { userId: String, role: String, i18n: Object }

  connect() {
    this.isMac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent)
    this.modKeyTargets.forEach(el => { el.textContent = this.isMac ? "⌘ K" : "Ctrl K" })

    this.onKeydown = this.keydown.bind(this)
    document.addEventListener("keydown", this.onKeydown)
    this.pendingG = null
    this.recordRecent()
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKeydown)
    clearTimeout(this.pendingG)
    // Turbo snapshots the page: don't cache it with the palette open
    this.modalInstance()?.hide()
    this.helpInstance()?.hide()
  }

  // ---- Keyboard -------------------------------------------------------------

  keydown(event) {
    // Chrome's autofill fires keydown events with no key
    if (typeof event.key !== "string") return

    if (event.ctrlKey && !event.metaKey && !event.altKey && (event.code === "Space" || event.key === " ")) {
      if (this.otherModalOpen()) return
      event.preventDefault()
      this.open()
      return
    }

    // Ctrl/⌘+K opens the palette - except on the report builder, whose own Ctrl+K
    // palette (command_palette_controller.js) is more useful there.
    if ((event.metaKey || event.ctrlKey) && !event.altKey && event.key.toLowerCase() === "k") {
      if (document.querySelector("[data-command-palette-target='modal']")) return
      if (this.otherModalOpen()) return
      event.preventDefault()
      this.open()
      return
    }

    // H1, H2, H3 — Alt+T / N / E / D open Quick Capture on the Task / Note / Event / Document tab. Not while typing or with a
    // popup open (E1, E2, E4). Ctrl is excluded because AltGr, which types special characters, reports as Ctrl+Alt.
    const quickTab = event.altKey && !event.ctrlKey && !event.metaKey && !event.shiftKey && QUICK_CAPTURE_KEYS[event.code]
    if (quickTab) {
      if (this.isTyping(event.target) || this.anyModalOpen()) return
      if (!this.quickCaptureAllowed() || !this.quickCaptureOffers(quickTab)) return
      // Also stops the browser's own use of the key (Alt+D address bar, Alt+E menu)
      event.preventDefault()
      this.openQuickCapture(quickTab)
      return
    }

    if (event.metaKey || event.ctrlKey || event.altKey) return
    if (this.isTyping(event.target) || this.anyModalOpen()) return

    if (this.pendingG) {
      clearTimeout(this.pendingG)
      this.pendingG = null
      const target = this.goToTargets().find(t => t.key === event.key.toLowerCase())
      if (target) {
        event.preventDefault()
        this.visit(target.url)
      }
      return
    }

    // H23 — Q opens the Quick view sidebar of this page's record (only on a page that has one), and
    // closes it when it is already open. After the guards above.
    if (event.key.toLowerCase() === "q" && this.quickCaptureAllowed()) {
      event.preventDefault()
      this.toggleQuickView()
      return
    }

    // H36 — S opens the Support Assistant on any page that has it (the layout draws it only for users who
    // may use it). After the pending-g branch, so "g s" still goes to Investors (E49); after the typing
    // guard, so an "s" typed in a box stays an "s" (E50).
    // The Jarvis front door (add-jarvis-slow-brain H320) moves the icon to Jarvis: S is not offered then
    if (event.key.toLowerCase() === "s" && document.querySelector("[data-support-assistant-window]") && !document.querySelector("[data-jarvis-front-door]")) {
      event.preventDefault()
      window.dispatchEvent(new CustomEvent("support-assistant:open"))
      return
    }

    if (event.key === "g") {
      this.pendingG = setTimeout(() => { this.pendingG = null }, SEQUENCE_TIMEOUT_MS)
    } else if (event.key === "?") {
      event.preventDefault()
      this.showHelp()
    }
  }

  // Q and the palette's "Quick view": close the sidebar if open, otherwise load it into the layout's
  // quick_view frame (quick_view_controller slides it in). E19 — no record on the page, nothing happens.
  toggleQuickView() {
    const open = document.querySelector(".quick-view.show")
    if (open) {
      window.bootstrap?.Offcanvas.getInstance(open)?.hide()
      return
    }
    const url = document.getElementById("quick-capture-menu")?.dataset.quickCaptureQuickViewUrl
    const frame = document.getElementById("quick_view")
    if (url && frame) frame.src = url
  }

  // E13 — fund-side users only (the Quick menu is not rendered for investors either)
  quickCaptureAllowed() {
    return !!this.roleValue && this.roleValue !== "investor" && !!document.getElementById("event_modal")
  }

  // Alt+D needs a record to put the document on: the Quick menu carries its URL only where there is one
  quickCaptureOffers(tab) {
    return tab !== "document" || !!document.getElementById("quick-capture-menu")?.dataset.quickCaptureDocumentUrl
  }

  // Load the popup into the shared event_modal frame (layouts/modernize), as the Quick menu's
  // "Add task" link does. Without a Quick menu on the page (no breadcrumbs) the popup opens
  // with no record: "Just for me".
  openQuickCapture(tab) {
    const menu = document.getElementById("quick-capture-menu")
    const key = `quickCapture${tab.charAt(0).toUpperCase()}${tab.slice(1)}Url`
    const url = menu?.dataset[key] || `/quick_capture/new?tab=${encodeURIComponent(tab)}`
    document.getElementById("event_modal").src = url
  }

  isTyping(el) {
    return el.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(el.tagName)
  }

  // The Quick view sidebar doesn't count: it is a side panel, and Alt+T / N / E and Q must keep working
  // while it is open (E21) - what they add shows up in it
  anyModalOpen() {
    return !!document.querySelector(".modal.show, .offcanvas.show:not(.quick-view)")
  }

  // Don't stack the palette over a confirm dialog or the theme panel
  otherModalOpen() {
    return [...document.querySelectorAll(".modal.show, .offcanvas.show:not(.quick-view)")].some(el => el !== this.modalTarget && el !== this.helpTarget)
  }

  // ---- Palette --------------------------------------------------------------

  open(event) {
    event?.preventDefault()
    this.helpInstance()?.hide()
    this.items = this.collectItems()
    this.inputTarget.value = ""
    this.render()
    const modal = this.modalInstance(true)
    this.modalTarget.addEventListener("shown.bs.modal", () => this.inputTarget.focus(), { once: true })
    modal.show()
  }

  search() {
    this.render()
  }

  navigate(event) {
    const options = this.options()
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      event.preventDefault()
      if (!options.length) return
      const step = event.key === "ArrowDown" ? 1 : -1
      this.select((this.selected + step + options.length) % options.length)
    } else if (event.key === "Enter") {
      event.preventDefault()
      options[this.selected]?.click()
    }
  }

  options() {
    return [...this.resultsTarget.querySelectorAll("[role=option]")]
  }

  select(index) {
    const options = this.options()
    options.forEach((el, i) => {
      const on = i === index
      el.classList.toggle("active", on)
      el.setAttribute("aria-selected", on ? "true" : "false")
      if (on) {
        el.scrollIntoView({ block: "nearest" })
        this.inputTarget.setAttribute("aria-activedescendant", el.id)
      }
    })
    this.selected = index
  }

  render() {
    const query = this.inputTarget.value.trim().toLowerCase()
    const terms = query.split(/\s+/).filter(Boolean)
    const results = this.resultsTarget
    results.replaceChildren()

    let shown = 0
    this.groupOrder().forEach(group => {
      let items = this.items.filter(item => item.group === group)
      if (terms.length) {
        items = items
          .map(item => ({ item, score: this.score(item, terms) }))
          .filter(r => r.score > 0)
          .sort((a, b) => b.score - a.score)
          .map(r => r.item)
      } else if (group === "go") {
        // An empty query lists the shortcut destinations, not the whole sidebar
        items = items.filter(item => item.shortcut)
      }
      if (!items.length) return

      const heading = document.createElement("div")
      heading.className = "palette-group"
      heading.setAttribute("role", "presentation")
      heading.textContent = this.groupLabel(group)
      results.append(heading)

      items.slice(0, terms.length ? 12 : 8).forEach(item => {
        results.append(this.renderItem(item, shown))
        shown += 1
      })
    })

    if (!shown) {
      const empty = document.createElement("div")
      empty.className = "palette-empty"
      empty.textContent = this.t("no_results")
      results.append(empty)
    }
    this.select(0)
  }

  renderItem(item, index) {
    const el = document.createElement("button")
    el.type = "button"
    el.id = `app-palette-option-${index}`
    el.className = "palette-item"
    el.setAttribute("role", "option")
    el.addEventListener("click", () => this.run(item))
    el.addEventListener("mousemove", () => { if (this.selected !== index) this.select(index) })

    const icon = document.createElement("i")
    icon.className = `ti ${item.icon || "ti-arrow-right"} palette-item-icon`
    icon.setAttribute("aria-hidden", "true")

    const text = document.createElement("span")
    text.className = "palette-item-text"
    const label = document.createElement("span")
    label.className = "palette-item-label"
    label.textContent = item.label
    text.append(label)
    if (item.sublabel) {
      const sub = document.createElement("span")
      sub.className = "palette-item-sublabel"
      sub.textContent = item.sublabel
      text.append(sub)
    }
    el.append(icon, text)

    if (item.shortcut) {
      const keys = document.createElement("span")
      keys.className = "palette-item-keys"
      item.shortcut.split(" ").forEach(k => {
        const kbd = document.createElement("kbd")
        kbd.textContent = k
        keys.append(kbd)
      })
      el.append(keys)
    }
    return el
  }

  // All terms must match; label hits outrank sublabel hits, prefixes outrank infixes
  score(item, terms) {
    const label = item.label.toLowerCase()
    const sub = (item.sublabel || "").toLowerCase()
    let total = 0
    for (const term of terms) {
      if (label.startsWith(term)) total += 30
      else if (label.split(/[\s/·-]+/).some(w => w.startsWith(term))) total += 20
      else if (label.includes(term)) total += 10
      else if (sub.includes(term)) total += 4
      else return 0
    }
    return total
  }

  run(item) {
    // H13 — an entry that opens another popup waits until the palette has finished closing:
    // Bootstrap won't show a second modal while the first is still fading out
    if (item.afterClose && this.modalTarget.classList.contains("show")) {
      this.modalTarget.addEventListener("hidden.bs.modal", () => item.action(), { once: true })
      this.modalInstance()?.hide()
      return
    }
    this.modalInstance()?.hide()
    if (item.action) item.action()
    else if (item.url) this.visit(item.url)
  }

  visit(url) {
    if (window.Turbo) window.Turbo.visit(url)
    else window.location.href = url
  }

  groupOrder() {
    return ["page", "recent", "go", "general"]
  }

  groupLabel(group) {
    if (group === "page") return this.pageTitle ? `${this.t("group_page")} · ${this.pageTitle}` : this.t("group_page")
    return this.t(`group_${group}`)
  }

  // ---- Sources --------------------------------------------------------------

  collectItems() {
    return [
      ...this.pageItems(),
      ...this.recentItems(),
      ...this.sidebarItems(),
      ...this.generalItems(),
    ]
  }

  pageItems() {
    const items = []
    this.pageTitle = null
    document.querySelectorAll("script[type='application/json'][data-page-actions]").forEach(script => {
      let data
      try { data = JSON.parse(script.textContent) } catch { return }
      if (data.title && !this.pageTitle) this.pageTitle = data.title
      ;(data.actions || []).forEach(a => {
        if (a.label && a.url) items.push({ group: "page", label: a.label, url: a.url, icon: a.icon || "ti-bolt" })
      })
    })

    const url = new URL(window.location.href)
    const [, resource, id] = url.pathname.split("/")
    const onRecord = /^[a-z_]+$/.test(resource || "") && /^\d+$/.test(id || "") && url.pathname.split("/").length === 3
    const staff = this.roleValue && this.roleValue !== "investor"

    // H13 — Quick Capture from the palette, for fund-side users on any page (the popup links the
    // page's record the same way the Alt+T / N / E keys do)
    if (this.quickCaptureAllowed()) {
      ;[["task", "ti-checkbox", "Alt T"], ["note", "ti-notes", "Alt N"], ["event", "ti-calendar-plus", "Alt E"], ["document", "ti-file-plus", "Alt D"]].forEach(([tab, icon, key]) => {
        if (!this.quickCaptureOffers(tab)) return
        items.push({ group: "page", label: this.t(`add_${tab}`), icon, shortcut: key, afterClose: true,
                     action: () => this.openQuickCapture(tab) })
      })
      const quickViewUrl = document.getElementById("quick-capture-menu")?.dataset.quickCaptureQuickViewUrl
      if (quickViewUrl) {
        items.push({ group: "page", label: this.t("quick_view"), icon: "ti-layout-sidebar-right", shortcut: "q",
                     action: () => this.toggleQuickView() })
      }
    }

    if (onRecord && staff) {
      const withParams = params => {
        const u = new URL(window.location.href)
        Object.entries(params).forEach(([k, v]) => u.searchParams.set(k, v))
        return u.pathname + u.search
      }
      items.push(
        { group: "page", label: this.t("audit_trail"), icon: "ti-history", url: withParams({ audit_trail: "true" }) },
        { group: "page", label: this.t("compliance_checks"), icon: "ti-shield-check", url: withParams({ ai_checks: "true", rule_type: "compliance" }) },
        { group: "page", label: this.t("calendar"), icon: "ti-calendar-event", url: `/events?owner_type=${encodeURIComponent(resource)}&owner_id=${encodeURIComponent(id)}` },
      )
    } else if (resource && !id && document.querySelector("#sidebarnav")) {
      const u = new URL(window.location.href)
      u.searchParams.set("filter", "true")
      items.push({ group: "page", label: this.t("filter"), icon: "ti-filter", url: u.pathname + u.search })
      const category = REPORT_CATEGORIES[resource]
      if (category && staff) {
        items.push({
          group: "page", label: this.t("category_reports", { category }), icon: "ti-report-analytics",
          url: `/reports?category=${encodeURIComponent(category)}`,
        })
      }
    }
    return items
  }

  sidebarItems() {
    const shortcuts = new Map(this.goToTargets().map(t => [t.url, `g ${t.key}`]))
    const seen = new Set()
    const items = []
    document.querySelectorAll("#sidebarnav a.sidebar-link:not(.has-arrow)").forEach(link => {
      const href = link.getAttribute("href")
      if (!href || href.startsWith("javascript") || seen.has(href)) return
      seen.add(href)
      const label = link.querySelector(".hide-menu")?.textContent.trim()
      if (!label) return
      const iconClass = [...(link.querySelector("i.ti")?.classList || [])].find(c => c.startsWith("ti-") && c !== "ti-point")
      items.push({
        group: "go",
        label,
        // "Funds › Funds" says nothing: drop a trail that just repeats the label
        sublabel: this.sidebarTrail(link).filter(t => t !== label).join(" › "),
        icon: iconClass || this.sidebarGroupIcon(link),
        url: href,
        shortcut: shortcuts.get(href),
      })
    })
    return items
  }

  sidebarTrail(link) {
    const trail = []
    let li = link.closest("li.sidebar-item")?.parentElement?.closest("li.sidebar-item")
    while (li) {
      const label = li.querySelector(":scope > a .hide-menu")?.textContent.trim()
      if (label) trail.unshift(label)
      li = li.parentElement?.closest("li.sidebar-item")
    }
    return trail
  }

  sidebarGroupIcon(link) {
    let li = link.closest("li.sidebar-item")
    while (li?.parentElement?.closest("li.sidebar-item")) li = li.parentElement.closest("li.sidebar-item")
    return [...(li?.querySelector(":scope > a i.ti")?.classList || [])].find(c => c.startsWith("ti-"))
  }

  // Shortcut destinations the user can actually reach (their sidebar has the link)
  goToTargets() {
    const links = [...document.querySelectorAll("#sidebarnav a.sidebar-link:not(.has-arrow)")]
    return GO_TO.flatMap(({ key, path, always }) => {
      const link = links.find(a => {
        try { return new URL(a.href).pathname === path } catch { return false }
      })
      if (link) return [{ key, url: link.getAttribute("href") }]
      return always ? [{ key, url: path }] : []
    })
  }

  generalItems() {
    const items = [
      { group: "general", label: this.t("notifications"), icon: "ti-bell", url: "/notifications", shortcut: "g n" },
      { group: "general", label: this.t("uploads"), icon: "ti-upload", url: "/import_uploads" },
      { group: "general", label: this.t("shortcuts"), icon: "ti-keyboard", shortcut: "?", action: () => this.showHelp() },
    ]
    if (document.getElementById("settings-offcanvas")) {
      items.push({
        group: "general", label: this.t("theme"), icon: "ti-palette",
        action: () => window.bootstrap?.Offcanvas.getOrCreateInstance(document.getElementById("settings-offcanvas")).show(),
      })
    }
    if (document.querySelector("[data-bs-target='#logoutModal']")) {
      items.push({
        group: "general", label: this.t("logout"), icon: "ti-logout",
        action: () => window.bootstrap?.Modal.getOrCreateInstance(document.getElementById("logoutModal")).show(),
      })
    }
    return items
  }

  // ---- Recently viewed ------------------------------------------------------

  recentKey() {
    return this.userIdValue ? `irm.palette.recent.${this.userIdValue}` : null
  }

  readRecent() {
    const key = this.recentKey()
    if (!key) return []
    try { return JSON.parse(localStorage.getItem(key)) || [] } catch { return [] }
  }

  // A record page (/resource/123) with breadcrumbs: remember it under its last crumb
  recordRecent() {
    const key = this.recentKey()
    const path = window.location.pathname
    if (!key || !/^\/[a-z_]+\/\d+$/.test(path)) return
    // .breadcrumb-text: each crumb's label, link or not (this page's own crumb is plain text,
    // layouts/_breadcrumbs); the house icon and the phone-only "…" menu are not crumbs
    const crumbs = [...document.querySelectorAll("#page_breadcrumbs .breadcrumb-item .breadcrumb-text")]
      .map(a => a.textContent.trim()).filter(Boolean)
    // "Home" is an icon now, no longer a crumb with text: a one-crumb page keeps "Home" as its sublabel
    if (crumbs.length < 1) return
    const entry = { url: path, label: crumbs[crumbs.length - 1], sublabel: crumbs[crumbs.length - 2] || "Home" }
    const list = [entry, ...this.readRecent().filter(r => r.url !== path)].slice(0, RECENT_MAX)
    try { localStorage.setItem(key, JSON.stringify(list)) } catch { /* storage unavailable */ }
  }

  recentItems() {
    const here = window.location.pathname
    return this.readRecent()
      .filter(r => r && r.url && r.label && r.url !== here)
      .map(r => ({ group: "recent", label: String(r.label), sublabel: r.sublabel ? String(r.sublabel) : "", url: r.url, icon: "ti-clock" }))
  }

  // ---- Shortcut help --------------------------------------------------------

  showHelp(event) {
    event?.preventDefault()
    this.modalInstance()?.hide()
    // Only list "g" shortcuts this user can use
    const available = new Set(this.goToTargets().map(t => t.key))
    this.helpTarget.querySelectorAll("[data-go-key]").forEach(row => {
      row.hidden = !available.has(row.dataset.goKey)
    })
    this.helpInstance(true).show()
  }

  // ---- Helpers --------------------------------------------------------------

  modalInstance(create = false) {
    if (!this.hasModalTarget || !window.bootstrap) return null
    return create ? window.bootstrap.Modal.getOrCreateInstance(this.modalTarget) : window.bootstrap.Modal.getInstance(this.modalTarget)
  }

  helpInstance(create = false) {
    if (!this.hasHelpTarget || !window.bootstrap) return null
    return create ? window.bootstrap.Modal.getOrCreateInstance(this.helpTarget) : window.bootstrap.Modal.getInstance(this.helpTarget)
  }

  t(key, vars = {}) {
    let s = this.i18nValue[key] || key
    Object.entries(vars).forEach(([k, v]) => { s = s.replace(`%{${k}}`, v) })
    return s
  }
}
