import { Controller } from "@hotwired/stimulus"
import { GO_TO } from "controllers/app_palette_controller"

// Left sidebar navigation (layouts/_sidebar.html.erb).
//
// Replaces the theme's public/modernize/js/sidebarmenu.js for the modernize layout.
// That script only highlighted a link whose href matched the URL *exactly*, so any
// show/edit page (/funds/12), paginated or filtered list (/investors?page=2) left the
// sidebar with nothing selected and every group collapsed. It was also bound once on
// $(document).ready, never on Turbo renders.
//
// The partial is fragment-cached per user, so the active state cannot be rendered
// server-side - it is worked out here on every connect (i.e. every Turbo render).
//
// Also provides a "Find in menu" filter (focus with "/") and the menu's tooltips: an
// item's data-hint plus its "g x" shortcut.
export default class extends Controller {
  static targets = ["filter", "empty"]

  connect() {
    this.boundShortcut = this.shortcut.bind(this)
    document.addEventListener("keydown", this.boundShortcut)
    this.highlightCurrent()
    this.initTooltips()
  }

  disconnect() {
    document.removeEventListener("keydown", this.boundShortcut)
    this.tooltips?.forEach(t => t.dispose())
    this.tooltips = []
  }

  // ---- Tooltips --------------------------------------------------------------

  initTooltips() {
    const Tooltip = window.bootstrap?.Tooltip
    if (!Tooltip) return
    const shortcuts = new Map(GO_TO.map(g => [g.path, `g ${g.key}`]))
    this.tooltips = [...this.element.querySelectorAll("#sidebarnav a.sidebar-link")].map(link => {
      let path = null
      try { path = new URL(link.href).pathname } catch { /* javascript: links */ }
      const shortcut = !link.classList.contains("has-arrow") && path && shortcuts.get(path)
      // Only the first link to a path shows its shortcut (/tasks appears several times)
      if (shortcut) shortcuts.delete(path)
      return Tooltip.getOrCreateInstance(link, {
        placement: "right",
        trigger: "hover",
        html: false,
        // An empty title means Bootstrap shows nothing (no hint, no shortcut)
        title: () => this.tooltipText(link, shortcut),
      })
    })
  }

  // No label-only tooltips for mini-sidebar mode: hovering the mini sidebar already
  // expands it (theme CSS), so the labels are on screen whenever a tooltip could be.
  tooltipText(link, shortcut) {
    const parts = []
    if (link.dataset.hint) parts.push(link.dataset.hint)
    if (shortcut) parts.push(`⌨ ${shortcut}`)
    return parts.filter(Boolean).join(" · ")
  }

  // ---- Group expand / collapse -------------------------------------------

  toggle(event) {
    const link = event.currentTarget
    event.preventDefault()
    const submenu = link.nextElementSibling
    if (!submenu) return

    const opening = !submenu.classList.contains("in")
    if (opening) {
      // Accordion: close the sibling groups at the same level
      const list = link.closest("li").parentElement
      list.querySelectorAll(":scope > li > a.has-arrow").forEach(other => {
        if (other !== link) this.setOpen(other, false)
      })
    }
    this.setOpen(link, opening)
  }

  setOpen(link, open) {
    const submenu = link.nextElementSibling
    if (!submenu) return
    submenu.classList.toggle("in", open)
    link.setAttribute("aria-expanded", open ? "true" : "false")
  }

  // ---- Active item -------------------------------------------------------

  highlightCurrent() {
    const best = this.bestMatch()
    if (!best) return

    best.classList.add("active")
    best.setAttribute("aria-current", "page")

    // Open every ancestor group and mark the top-level item as selected
    let li = best.closest("li.sidebar-item")
    while (li && this.element.contains(li)) {
      const parentList = li.parentElement
      if (parentList.id === "sidebarnav") {
        li.classList.add("selected")
        break
      }
      const groupLink = parentList.previousElementSibling
      if (groupLink?.matches("a.has-arrow")) {
        groupLink.classList.add("active")
        this.setOpen(groupLink, true)
      }
      li = parentList.closest("li.sidebar-item")
    }
  }

  // Score every leaf link against the current URL and return the best one:
  //   exact path + query                         > same path, link's params all present
  //   > current path is under the link's path     (/funds/12 -> /funds)
  // Ties go to the link with fewer query params (the plain list beats a filtered view).
  bestMatch() {
    const here = new URL(window.location.href)
    const hereParams = here.searchParams
    let best = null
    let bestScore = 0

    this.leafLinks().forEach(link => {
      let url
      try { url = new URL(link.href) } catch { return }
      if (url.origin !== here.origin || url.pathname === "/") return

      const path = url.pathname.replace(/\/$/, "")
      const herePath = here.pathname.replace(/\/$/, "")
      const params = [...url.searchParams]
      const paramsMatch = params.every(([k, v]) => hereParams.get(k) === v)

      let score = 0
      if (path === herePath && url.search === here.search) {
        score = 3000
      } else if (path === herePath && paramsMatch) {
        score = 2000 + params.length * 10
      } else if (path === herePath) {
        score = 1500 - params.length
      } else if (herePath.startsWith(path + "/")) {
        score = 1000 + path.length - params.length
      }

      if (score > bestScore) {
        best = link
        bestScore = score
      }
    })
    return best
  }

  leafLinks() {
    return [...this.element.querySelectorAll("a.sidebar-link:not(.has-arrow)")]
  }

  // ---- Find in menu ------------------------------------------------------

  shortcut(event) {
    if (event.key !== "/" || event.metaKey || event.ctrlKey || event.altKey) return
    const t = event.target
    if (t.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(t.tagName)) return
    if (!this.hasFilterTarget || this.filterTarget.offsetParent === null) return
    // Below the xl breakpoint the sidebar is translated off-screen, not hidden
    if (this.filterTarget.getBoundingClientRect().right <= 0) return
    event.preventDefault()
    this.filterTarget.focus()
  }

  filterKeydown(event) {
    if (event.key === "Escape") {
      this.filterTarget.value = ""
      this.filter()
      this.filterTarget.blur()
    } else if (event.key === "Enter") {
      event.preventDefault()
      const first = this.leafLinks().find(link => !link.closest("li").hidden)
      if (first && this.filterTarget.value.trim()) first.click()
    }
  }

  filter() {
    const query = this.filterTarget.value.trim().toLowerCase()
    const items = [...this.element.querySelectorAll("#sidebarnav li.sidebar-item")]

    if (!query) {
      items.forEach(li => { li.hidden = false })
      this.element.querySelectorAll("#sidebarnav hr, #sidebarnav .nav-small-cap").forEach(el => { el.hidden = false })
      // Restore the normal state: everything closed except the current page's groups
      this.element.querySelectorAll("a.has-arrow").forEach(a => {
        if (this.savedOpen) this.setOpen(a, this.savedOpen.has(a))
      })
      this.savedOpen = null
      if (this.hasEmptyTarget) this.emptyTarget.hidden = true
      return
    }

    if (!this.savedOpen) {
      this.savedOpen = new Set(
        [...this.element.querySelectorAll("a.has-arrow")].filter(a => a.nextElementSibling?.classList.contains("in"))
      )
    }

    // A leaf matches on its own label or any of its group labels, so typing a
    // group name ("tasks") lists the whole group.
    let anyVisible = false
    items.slice().reverse().forEach(li => {
      const link = li.querySelector(":scope > a.sidebar-link")
      if (link?.classList.contains("has-arrow")) {
        const visibleChild = li.querySelector(":scope > ul > li.sidebar-item:not([hidden])")
        li.hidden = !visibleChild
        this.setOpen(link, !!visibleChild)
      } else {
        const match = this.searchText(li).includes(query)
        li.hidden = !match
        if (match) anyVisible = true
      }
    })
    this.element.querySelectorAll("#sidebarnav hr, #sidebarnav .nav-small-cap").forEach(el => { el.hidden = true })
    if (this.hasEmptyTarget) this.emptyTarget.hidden = anyVisible
  }

  searchText(li) {
    const labels = []
    let node = li
    while (node && this.element.contains(node)) {
      const label = node.querySelector(":scope > a .hide-menu")
      if (label) labels.push(label.textContent)
      node = node.parentElement.closest("li.sidebar-item")
    }
    return labels.join(" ").toLowerCase()
  }
}
