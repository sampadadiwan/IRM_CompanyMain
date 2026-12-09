import { Controller } from "@hotwired/stimulus"

// Phones only: turns a row of action buttons (show-page actions, index-page header buttons) into
//   * a QUICK BAR of up to 2 icon tiles - the row's plain buttons, in page order - plus a "More"
//     tile, and
//   * a slide-up BOTTOM SHEET behind "More" holding everything else, as grouped cards: each
//     dropdown in the row ("Actions ▾", "Reports ▾") and each hover submenu becomes a titled card,
//     destructive actions (Delete) get their own red card at the end, and long sheets get a
//     search box. Neither nested dropdowns nor hover work on a touch screen.
// A row of at most 3 plain buttons and nothing else becomes 3 tiles and no "More".
//
// DESKTOP IS UNTOUCHED - the contract this controller is built around:
//   * Nothing in the DOM changes unless PHONE_QUERY matches. connect() on a desktop-width window
//     only registers listeners; the row's markup stays byte-for-byte what the server rendered.
//   * All styling lives in custom/mobile_actions.scss, wholly inside the same media query, and
//     only targets elements this controller creates (which exist only on phones).
//   * Widening the window (tablet rotation, desktop resize) puts every node back exactly where it
//     came from. features/core/mobile_action_menu.feature checks both widths.
//
// The real elements are MOVED, never cloned, and the bar and sheet are built INSIDE the controller
// element:
//   * workflow-gate / tooltip controllers on the row look buttons up inside this element.
//   * confirm#popup (on <body>) uses the clicked button's own form - a clone would have none wired.
//   * rule-validation wrappers and hidden confirm-message divs are found by id - clones would
//     duplicate ids, and so would Cucumber's click-by-id steps.
//
// Usage: put data-controller="mobile-actions" on the element whose children are the buttons.
//   <div class="d-flex gap-2" data-controller="mobile-actions"> <a class="btn">Edit</a> ... </div>
// A child with data-mobile-actions-keep stays in the row on phones, as do search/filter forms;
// icon-only buttons are never tiles - they sit beside the bar, at its right end.
// data-mobile-actions-pin on a button makes it a quick-bar tile first.

// Bootstrap's md breakpoint: below 768px is a phone. Must match custom/mobile_actions.scss.
const PHONE_QUERY = "(max-width: 767.98px)"

// Fewer actionable children than this and the row already fits - leave it alone.
const MIN_ACTIONS_TO_COLLAPSE = 2

// Quick-bar size - never more than 3 cells, so labels stay readable on a phone: at most 2 tiles
// before "More", or 3 tiles alone when nothing is left for a sheet
const TILES_WITH_MORE = 2
const TILES_WITHOUT_MORE = 3

// The sheet shows a search box above this many actions
const SEARCH_ABOVE = 8

// What counts as a destructive action: kept out of the quick bar, shown last in a red card
const DESTRUCTIVE = ".btn-danger, .btn-outline-danger, .text-danger"

// What counts as a tappable action inside the sheet (for search and the item count)
const CLICKABLE = "a[href], button, input[type=submit], .dropdown-item"

export default class extends Controller {
  connect() {
    // Undo log of every node moved: [{ node, parent, next }], replayed in reverse on expand
    this.moves = []
    this.wrapper = null

    // Re-evaluate whenever the window crosses the breakpoint
    this.mediaQuery = window.matchMedia(PHONE_QUERY)
    this.onMediaChange = () => this.sync()
    this.mediaQuery.addEventListener("change", this.onMediaChange)

    // Turbo snapshots the page for its back/forward cache before leaving it; restore the server
    // markup first, so a cached page that reconnects doesn't find a half-collapsed row
    this.onBeforeCache = () => this.expand()
    document.addEventListener("turbo:before-cache", this.onBeforeCache)

    this.sync()
  }

  disconnect() {
    this.mediaQuery.removeEventListener("change", this.onMediaChange)
    document.removeEventListener("turbo:before-cache", this.onBeforeCache)
    this.expand()
  }

  // Collapse on a phone, expand otherwise - the single entry point for both states
  sync() {
    if (this.mediaQuery.matches) {
      this.collapse()
    } else {
      this.expand()
    }
  }

  // --- collapse / expand ------------------------------------------------------------------------

  collapse() {
    // Already collapsed (e.g. a second change event) - nothing to do
    if (this.wrapper) return

    // A marked row inside another marked row (a shared header whose block holds a marked partial):
    // the outer row collapses it whole into its own sheet, so this one stays as it is
    if (this.element.parentElement?.closest('[data-controller~="mobile-actions"]')) return

    // Only element children that hold a button/menu item; text, filters, hidden helpers stay
    const actions = Array.from(this.element.children).filter((child) => this.isAction(child))
    if (actions.length < MIN_ACTIONS_TO_COLLAPSE) return

    // Split into quick-bar tiles and the rest (which goes behind "More")
    const { tiles, rest } = this.splitTiles(actions)

    // Build the bar where the first action sat, so it takes that action's place in the row
    this.wrapper = document.createElement("div")
    this.wrapper.className = "mobile-actions"
    this.element.insertBefore(this.wrapper, actions[0])
    this.bar = document.createElement("div")
    this.bar.className = "mobile-actions__bar"
    this.wrapper.appendChild(this.bar)

    // Hidden holding pen for emptied dropdown wrappers (their toggle buttons) and dividers. Inline
    // display:none rather than the hidden attribute: Bootstrap's [hidden] loses to d-flex utilities.
    this.stash = document.createElement("div")
    this.stash.style.display = "none"
    this.stash.className = "mobile-actions__stash"
    this.wrapper.appendChild(this.stash)

    // Tiles: the real buttons, moved into the bar in page order
    tiles.forEach((child) => this.moveInto(this.bar, child))

    // Icon-only buttons (the round guide "i", a grid-view toggle) would be unlabelled tiles, but
    // left in the row they'd sit stranded on a line of their own under the full-width bar - so
    // they move beside the bar, at its right end, keeping their own look
    const extras = Array.from(this.element.children).filter((child) => this.isIconOnlyButton(child))
    if (extras.length > 0) {
      const holder = document.createElement("div")
      holder.className = "mobile-actions__extras"
      this.wrapper.insertBefore(holder, this.stash)
      extras.forEach((child) => this.moveInto(holder, child))
    }

    // Everything else: into the sheet's grouped cards, behind a "More" tile
    if (rest.length > 0) {
      this.buildSheet()
      rest.forEach((child) => this.collapseChild(child))
      this.finishSheet()
    }
  }

  expand() {
    // Never collapsed (always the case on desktop) - nothing to undo
    if (!this.wrapper) return

    // Close the sheet and clear any search first: filtering marks the moved nodes, so the marks
    // must go before the nodes go home
    this.closeSheet()
    this.filter("")

    // Replay the undo log backwards: each node goes back before the sibling it had when moved
    for (let i = this.moves.length - 1; i >= 0; i--) {
      const { node, parent, next } = this.moves[i]
      parent.insertBefore(node, next && next.parentNode === parent ? next : null)
    }

    // Drop the bar, sheet, cards and titles this controller created
    this.wrapper.remove()
    this.wrapper = this.bar = this.sheet = this.body = this.stash = null
    this.group = this.groupTitle = this.dangerGroup = this.search = null
    this.moves = []
  }

  // --- quick bar ----------------------------------------------------------------------------------

  // Tiles are the plain buttons (no dropdown inside, not destructive), pinned ones first. When
  // every action is such a button and they fit, all become tiles and there is no "More".
  splitTiles(actions) {
    const candidates = actions.filter((child) => this.isTileCandidate(child))
    const pinned = candidates.filter((child) => child.matches("[data-mobile-actions-pin]") || child.querySelector("[data-mobile-actions-pin]"))
    const ordered = [...pinned, ...candidates.filter((child) => !pinned.includes(child))]

    // Everything fits as tiles: no sheet needed
    if (ordered.length === actions.length && ordered.length <= TILES_WITHOUT_MORE) {
      return { tiles: actions, rest: [] }
    }

    // Otherwise the first few tiles, keeping their page order in the bar, and the rest behind More
    const chosen = ordered.slice(0, TILES_WITH_MORE)
    return {
      tiles: actions.filter((child) => chosen.includes(child)),
      rest: actions.filter((child) => !chosen.includes(child))
    }
  }

  // A tile holds exactly one plain button: no dropdown, nothing destructive, not a group of buttons
  isTileCandidate(child) {
    if (this.topLevelMenus(child).length > 0) return false
    if (this.isDestructive(child)) return false
    const clickables = child.matches(".btn, .dropdown-item") ? 1 : child.querySelectorAll(".btn, .dropdown-item").length
    return clickables === 1
  }

  // --- the sheet (grouped cards) -----------------------------------------------------------------

  // The bottom sheet: a native <dialog> opened with showModal(). A modal dialog renders in the
  // browser's top layer, so it covers the screen from the true bottom edge even when an ancestor
  // has a transform (fading tab frames) or overflow:hidden - while staying INSIDE this element in
  // the DOM, which the controllers listed at the top rely on.
  buildSheet() {
    // The "More" tile that opens it, last in the quick bar
    const more = document.createElement("button")
    more.type = "button"
    more.className = "mobile-actions__more"
    more.setAttribute("aria-haspopup", "dialog")
    more.setAttribute("data-mobile-actions-toggle", "")
    more.innerHTML = '<i class="ti ti-dots"></i><span>More</span>'
    more.addEventListener("click", () => this.openSheet())
    this.bar.appendChild(more)

    const sheet = document.createElement("dialog")
    sheet.className = "mobile-actions__sheet"
    sheet.setAttribute("aria-label", "Actions")
    // Focusable itself, so openSheet() can focus it rather than its first button (the X's ring)
    sheet.setAttribute("tabindex", "-1")
    sheet.innerHTML = `
      <div class="mobile-actions__handle" aria-hidden="true"></div>
      <div class="mobile-actions__sheet-header">
        <span class="mobile-actions__sheet-title">Actions</span>
        <button type="button" class="btn-close" aria-label="Close"></button>
      </div>
      <div class="mobile-actions__body"></div>`
    this.body = sheet.querySelector(".mobile-actions__body")

    // Close on: the X, a tap on the dimmed backdrop (the click lands on the dialog itself, outside
    // its box), or a tap on any action - Bootstrap modals (the confirm popup) can't show above the
    // top layer, so the sheet must be gone before one opens. Capture phase: runs before the tapped
    // button's own handlers, and the button stays in the DOM, so its form/link still works.
    sheet.addEventListener("click", (event) => {
      const box = sheet.getBoundingClientRect()
      const onBackdrop = event.target === sheet &&
        (event.clientY < box.top || event.clientY > box.bottom || event.clientX < box.left || event.clientX > box.right)
      const onAction = event.target.closest("a[href], button, input[type=submit], .dropdown-item")
      if (onBackdrop || onAction) this.closeSheet()
    }, true)
    // Escape closes a modal dialog natively; keep the scroll lock and search in step
    sheet.addEventListener("close", () => {
      document.documentElement.classList.remove("mobile-actions-sheet-open")
      this.filter("")
    })

    this.wrapper.appendChild(sheet)
    this.sheet = sheet

    // Destructive actions collect here and are appended last by finishSheet()
    this.dangerGroup = document.createElement("div")
    this.dangerGroup.className = "mobile-actions__group mobile-actions__group--danger"
  }

  // After every action is placed: danger card last, empty cards dropped, search if the list is long
  finishSheet() {
    if (this.dangerGroup.children.length > 0) this.body.appendChild(this.dangerGroup)

    // A titled card that ended up empty (its dropdown held only a submenu) - drop it and its title
    this.body.querySelectorAll(".mobile-actions__group").forEach((group) => {
      if (group.children.length === 0) {
        const title = group.previousElementSibling
        if (title?.matches(".mobile-actions__group-title")) title.remove()
        group.remove()
      }
    })

    // Long sheets get a search box that filters the cards as you type
    const count = this.clickableItems().length
    if (count > SEARCH_ABOVE) {
      const box = document.createElement("label")
      box.className = "mobile-actions__search"
      box.innerHTML = `<i class="ti ti-search"></i><input type="search" placeholder="Search ${count} actions" aria-label="Search actions">`
      this.search = box.querySelector("input")
      this.search.addEventListener("input", () => this.filter(this.search.value))
      // A search input swallows Escape (it only clears the text) - close the sheet as elsewhere
      this.search.addEventListener("keydown", (event) => {
        if (event.key === "Escape") {
          event.preventDefault()
          this.closeSheet()
        }
      })
      this.body.prepend(box)
    }
  }

  openSheet() {
    if (!this.sheet || this.sheet.open) return
    this.sheet.showModal()
    // showModal() focuses the first button (the X, drawing its focus ring) - focus the sheet instead
    this.sheet.focus()
    // Stop the page scrolling behind the sheet (rule lives in the phone-only stylesheet)
    document.documentElement.classList.add("mobile-actions-sheet-open")
  }

  closeSheet() {
    if (this.sheet?.open) this.sheet.close()
    document.documentElement.classList.remove("mobile-actions-sheet-open")
  }

  // Search: hides card rows whose text doesn't match, and cards (with their titles) left empty.
  // Rows are marked with an attribute (styled display:none) - expand() clears it before restoring.
  filter(text) {
    if (!this.body) return
    const query = text.trim().toLowerCase()
    if (this.search && !query) this.search.value = ""
    this.body.querySelectorAll(".mobile-actions__group").forEach((group) => {
      let shown = 0
      Array.from(group.children).forEach((row) => {
        const match = !query || row.textContent.toLowerCase().includes(query)
        row.toggleAttribute("data-mobile-actions-filtered", !match)
        if (match && row.matches(CLICKABLE) || match && row.querySelector(CLICKABLE)) shown++
      })
      const hide = query && shown === 0
      group.toggleAttribute("data-mobile-actions-filtered", !!hide)
      const title = group.previousElementSibling
      if (title?.matches(".mobile-actions__group-title")) title.toggleAttribute("data-mobile-actions-filtered", !!hide)
    })
  }

  // --- placing one row child into the sheet ------------------------------------------------------

  collapseChild(child) {
    // Dropdowns inside this child that aren't themselves nested in another dropdown
    const menus = this.topLevelMenus(child)

    if (menus.length === 0) {
      // A plain button, button_to form, or wrapper around one (tooltip span, rule-validation div):
      // loose row buttons share one untitled card at the top of the sheet
      this.placeItem(child)
      return
    }

    // A split button's main half (any .btn outside the dropdown menus that isn't a toggle)
    child.querySelectorAll(".btn").forEach((btn) => {
      if (btn.matches('[data-bs-toggle="dropdown"]') || btn.closest(".dropdown-menu")) return
      this.placeItem(btn)
    })

    // Each dropdown becomes a titled card, its items moved out of it
    menus.forEach((menu) => {
      this.startGroup(this.labelFor(menu.parentElement))
      this.flattenMenu(menu)
      this.group = null
    })

    // The wrapper is now just its toggle button - hide it
    this.moveInto(this.stash, child)
  }

  // Moves a dropdown menu's items into cards; hover submenus, in-menu headers and dividers start
  // new cards (titled, titled, untitled)
  flattenMenu(menu) {
    Array.from(menu.children).forEach((item) => {
      const submenu = item.querySelector(":scope > .dropdown-menu")
      const header = item.matches(".dropdown-header") ? item : item.querySelector(":scope > .dropdown-header:only-child")
      if (submenu) {
        // li.dropdown-submenu: its toggle's text titles the card, its items follow
        this.startGroup(this.labelFor(item))
        this.flattenMenu(submenu)
        this.group = null
      } else if (header) {
        // An <h6 class="dropdown-header"> in the menu: becomes the next card's title
        this.startGroup(header.textContent.replace(/\s+/g, " ").trim())
        this.moveInto(this.stash, item)
      } else if (item.matches(".dropdown-divider") || item.querySelector(":scope > .dropdown-divider:only-child")) {
        // A divider: the next item starts a new (untitled) card
        this.group = null
        this.moveInto(this.stash, item)
      } else {
        this.placeItem(item)
      }
    })
  }

  // Destructive actions go to the red card at the end; everything else into the current card
  placeItem(node) {
    if (this.isDestructive(node)) {
      this.moveInto(this.dangerGroup, node)
    } else {
      this.moveInto(this.currentGroup(), node)
    }
  }

  // The card items are going into, created (untitled) on first use
  currentGroup() {
    if (!this.group) this.startGroup(null)
    return this.group
  }

  // A new card, with a title above it when given. A titled card still empty when another title
  // arrives (a dropdown that opens straight into a submenu: "Reports" then "Basic Reports")
  // merges into one title - "Reports › Basic Reports" - instead of leaving an empty card.
  startGroup(title) {
    if (title && this.group && this.group.children.length === 0 && this.groupTitle) {
      this.groupTitle.textContent = `${this.groupTitle.textContent} › ${title}`
      return
    }
    this.groupTitle = null
    if (title) {
      this.groupTitle = document.createElement("div")
      this.groupTitle.className = "mobile-actions__group-title"
      this.groupTitle.textContent = title
      this.body.appendChild(this.groupTitle)
    }
    this.group = document.createElement("div")
    this.group.className = "mobile-actions__group"
    this.body.appendChild(this.group)
  }

  // --- helpers -----------------------------------------------------------------------------------

  // A child counts as an action if it is, or contains, a button or a menu item
  isAction(child) {
    if (child.hasAttribute("data-mobile-actions-keep")) return false
    if (child.matches(".modal, template, script, style")) return false
    // Icon-only buttons (the round User Guide "i") are already small, and would be an unlabelled
    // tile - collapse() places them beside the bar instead
    if (child.textContent.trim() === "") return false
    // Search boxes and filters (a form with an input, select or textarea) are not buttons - a text
    // box inside a tile or sheet is unusable, so they stay in the row
    if (child.querySelector('input:not([type="hidden"]):not([type="submit"]):not([type="button"]), select, textarea')) return false
    return child.matches(".btn, .dropdown-item") ||
      child.querySelector(".btn, .dropdown-item") !== null
  }

  // A visible button with an icon and no text, not pinned in place with data-mobile-actions-keep
  isIconOnlyButton(child) {
    if (child === this.wrapper || child.hasAttribute("data-mobile-actions-keep")) return false
    if (child.matches(".modal, template, script, style")) return false
    if (child.textContent.trim() !== "") return false
    if (child.getClientRects().length === 0) return false
    return child.matches(".btn") || child.querySelectorAll(".btn").length === 1
  }

  isDestructive(node) {
    return node.matches(DESTRUCTIVE) || node.querySelector(DESTRUCTIVE) !== null
  }

  topLevelMenus(child) {
    return Array.from(child.querySelectorAll(".dropdown-menu"))
      .filter((menu) => {
        const outer = menu.parentElement.closest(".dropdown-menu")
        return !outer || !child.contains(outer)
      })
  }

  clickableItems() {
    return Array.from(this.body.querySelectorAll(".mobile-actions__group > *"))
      .filter((row) => row.matches(CLICKABLE) || row.querySelector(CLICKABLE))
  }

  // The visible label of a dropdown's toggle ("Actions", "Reports"), for its card title
  labelFor(container) {
    const toggle = container.querySelector(':scope > [data-bs-toggle="dropdown"], :scope > .dropdown-toggle') ||
      container.querySelector('[data-bs-toggle="dropdown"]')
    return toggle ? toggle.textContent.replace(/\s+/g, " ").trim() : ""
  }

  // Record where the node was, then append it to the target
  moveInto(target, node) {
    this.moves.push({ node, parent: node.parentNode, next: node.nextSibling })
    target.appendChild(node)
  }
}
