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

    if (event.key === "g") {
      this.pendingG = setTimeout(() => { this.pendingG = null }, SEQUENCE_TIMEOUT_MS)
    } else if (event.key === "?") {
      event.preventDefault()
      this.showHelp()
    }
  }

  isTyping(el) {
    return el.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(el.tagName)
  }

  anyModalOpen() {
    return !!document.querySelector(".modal.show, .offcanvas.show")
  }

  // Don't stack the palette over a confirm dialog or the theme panel
  otherModalOpen() {
    return [...document.querySelectorAll(".modal.show, .offcanvas.show")].some(el => el !== this.modalTarget && el !== this.helpTarget)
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
