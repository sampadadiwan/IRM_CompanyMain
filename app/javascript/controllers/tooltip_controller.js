import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  connect() {
    // console.log("TooltipController#connect", this.element)
    this.bootstrap = window.bootstrap
    if (!this.bootstrap?.Tooltip) {
      console.warn("Bootstrap Tooltip not found on window.bootstrap")
      return
    }

    this.initTooltips(this.element)

    // If this controller is on/near a dropdown, initialize tooltips when it opens.
    this.onDropdownShown = (event) => {
      // console.log("TooltipController: shown.bs.dropdown", event.target)
      // event.target is the dropdown toggle; menu is next to it in the DOM
      const dropdownRoot = event.target?.closest(".dropdown") || this.element
      this.initTooltips(dropdownRoot)
      // A tooltip inside the toggle first created by this scan is enabled; keep it off while its menu is open,
      // as onDropdownShow did for the ones that already existed
      this.setToggleTooltips(event.target, false)
    }

    document.addEventListener("shown.bs.dropdown", this.onDropdownShown)

    // A toggle's own tooltip would sit on top of the menu it just opened: keep it off while the menu is open.
    // event.target is the toggle; its tooltip lives on an element inside it (see initTooltips).
    this.onDropdownShow = (event) => this.setToggleTooltips(event.target, false)
    this.onDropdownHidden = (event) => this.setToggleTooltips(event.target, true)
    document.addEventListener("show.bs.dropdown", this.onDropdownShow)
    document.addEventListener("hidden.bs.dropdown", this.onDropdownHidden)

    // Listen for custom event to re-initialize tooltips if content changes dynamically
    this.onReinit = () => {
      // console.log("TooltipController: tooltip:reinit")
      this.initTooltips(this.element)
    }
    this.element.addEventListener("tooltip:reinit", this.onReinit)

    // Handle Turbo Frame loads. When a frame inside this controller's scope loads,
    // it triggers 'turbo:frame-load'. If the controller is ON the frame, connect() handles it.
    this.onFrameLoad = (event) => {
      // console.log("TooltipController: turbo:frame-load", event.target)
      // If the frame is a descendant of this controller, re-init.
      if (this.element.contains(event.target)) {
        // console.log("TooltipController: Initializing tooltips for frame", event.target)
        this.initTooltips(event.target)
      } else {
        // console.log("TooltipController: Frame loaded but not descendant of this.element", event.target)
      }
    }
    document.addEventListener("turbo:frame-load", this.onFrameLoad)

    // Also listen for turbo:render to handle global page/frame changes
    this.onTurboRender = () => {
      // console.log("TooltipController: turbo:render")
      this.initTooltips(this.element)
    }
    document.addEventListener("turbo:render", this.onTurboRender)

    // Cocoon (nested fields, e.g. "Add Fees") fires this via jQuery's `.trigger()`
    // (vendor/javascript/cocoon.min.js: `insertionNode.trigger("cocoon:after-insert", [$(node), e])`),
    // not a native dispatchEvent — a vanilla `document.addEventListener` never sees it, so this
    // has to be a jQuery handler. The extra arg is a jQuery collection built from an HTML string
    // (`$(node)`), and jQuery's HTML-string parsing can put a stray text node at index 0 when the
    // rendered template has leading whitespace — `$insertedNode[0]` is then not reliably an
    // Element, so don't try to scope the rescan to just it. Just re-run the full scan instead;
    // `getOrCreateInstance` is idempotent, so re-touching already-initialized tooltips is harmless.
    this.onCocoonInsert = () => {
      this.initTooltips(this.element)
    }
    $(document).on("cocoon:after-insert", this.onCocoonInsert)
  }

  disconnect() {
    // console.log("TooltipController#disconnect", this.element)
    if (!this.bootstrap?.Tooltip) return
    document.removeEventListener("shown.bs.dropdown", this.onDropdownShown)
    document.removeEventListener("show.bs.dropdown", this.onDropdownShow)
    document.removeEventListener("hidden.bs.dropdown", this.onDropdownHidden)
    document.removeEventListener("turbo:render", this.onTurboRender)
    document.removeEventListener("turbo:frame-load", this.onFrameLoad)
    $(document).off("cocoon:after-insert", this.onCocoonInsert)
    this.element.removeEventListener("tooltip:reinit", this.onReinit)

    // Dispose any tooltips we created
    this.tooltipElements?.forEach((el) => {
      this.bootstrap.Tooltip.getInstance(el)?.dispose()
    })
  }

  initialize() {
    // console.log("TooltipController#initialize")
    // Ensure we have an array to track elements
    this.tooltipElements = []
  }

  initTooltips(root) {
    // data-bs-title is included on its own (not just alongside data-bs-toggle="tooltip")
    // because a trigger's data-bs-toggle slot is sometimes already claimed by another
    // Bootstrap component (e.g. data-bs-toggle="modal") — Bootstrap only reads that
    // attribute for its own auto data-api, our getOrCreateInstance call below works on
    // any element regardless of what data-bs-toggle says, so data-bs-title alone is
    // enough to opt an element into a tooltip without disturbing its other behavior.
    const elements = Array.from(
      root.querySelectorAll("[data-bs-toggle='tooltip'], [data-toggle='tooltip'], [data-bs-title]")
    )
    // console.log(`TooltipController#initTooltips found ${elements.length} elements in`, root)

    // Track only the ones we touched so we can dispose later.
    this.tooltipElements = this.tooltipElements || []

    elements.forEach((el) => {
      // Bootstrap keeps one component instance per element. A Tooltip on a dropdown toggle stops the
      // Dropdown instance from being stored, so Bootstrap can't find it to close it when another menu
      // opens or the page is clicked - the menus pile up. The tooltip belongs on an element inside the toggle.
      if (el.matches("[data-bs-toggle='dropdown']")) {
        console.error("Tooltip skipped on a dropdown toggle: put data-bs-title on an inner <span>", el)
        return
      }
      this.bootstrap.Tooltip.getOrCreateInstance(el)
      if (!this.tooltipElements.includes(el)) this.tooltipElements.push(el)
    })
  }

  // Turn off (hide + disable) or back on the tooltips inside a dropdown toggle
  setToggleTooltips(toggle, enabled) {
    if (!(toggle instanceof Element)) return

    toggle.querySelectorAll("[data-bs-toggle='tooltip'], [data-toggle='tooltip'], [data-bs-title]").forEach((el) => {
      const tooltip = this.bootstrap.Tooltip.getInstance(el)
      if (!tooltip) return

      if (enabled) {
        tooltip.enable()
      } else {
        tooltip.hide()
        tooltip.disable()
      }
    })
  }
}
