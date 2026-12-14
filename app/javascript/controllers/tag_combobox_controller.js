import TagSuggest from "controllers/tag_suggest_controller"

// A plain, comma-separated text box that also offers its known tags: clicking into the box (or
// typing, or ↓) drops a list under it, and clicking an entry puts that tag in the box. The box can
// always be typed in and edited by hand, so tags that are not on the list still work.
// First used by the Stakeholder User form's Notification Topics.
//
// Built on tag-suggest (the same input / chip / list targets). What this adds: the list is a
// Bootstrap dropdown on the box, it narrows to what is being typed, and picking a tag completes the
// half-typed word instead of adding a second one after it.
export default class extends TagSuggest {
  // Show the list. Bootstrap's own click handler runs first and would close an open list when the
  // user clicks the box again to move the cursor; showing it here keeps it open.
  open() {
    this.listTarget.style.width = `${this.inputTarget.offsetWidth}px` // as wide as the box
    this.dropdown.show()
  }

  // ↓ from the box moves into the list; Bootstrap handles ↑/↓ and Escape from there
  openAndEnter(event) {
    event.preventDefault()
    this.open()
    this.chipTargets.find((chip) => !chip.classList.contains("d-none"))?.focus()
  }

  // Typing: narrow the list to the new text and make sure it is showing
  type() {
    this.sync()
    this.open()
  }

  add(event) {
    event.preventDefault()
    const tag = event.currentTarget.dataset.tag
    const words = this.words()
    const index = this.cursorIndex()

    // "Cap" + CapitalCall → "CapitalCall", not "Cap, CapitalCall". Any other word is left alone.
    if (this.isPartOf(words[index], tag)) words[index] = tag
    else words.push(tag)
    this.inputTarget.value = words.filter(Boolean).join(", ")

    // Let client-side validation and anything else listening see the change
    this.inputTarget.dispatchEvent(new Event("change", { bubbles: true }))

    // Back to the box, cursor at the end, so the user can pick another or carry on typing
    this.inputTarget.focus()
    this.inputTarget.setSelectionRange(this.inputTarget.value.length, this.inputTarget.value.length)
    this.sync()
  }

  // Offer the tags not in the box yet, narrowed to the half-typed word when it matches any of them
  sync() {
    const inBox = this.current().map((word) => word.toLowerCase())
    const typed = this.words()[this.cursorIndex()]
    const left = this.chipTargets.filter((chip) => !inBox.includes(chip.dataset.tag.toLowerCase()))
    const matching = left.filter((chip) => this.isPartOf(typed, chip.dataset.tag))
    const shown = matching.length > 0 ? matching : left

    this.chipTargets.forEach((chip) => chip.classList.toggle("d-none", !shown.includes(chip)))
    this.listTarget.classList.toggle("d-none", shown.length === 0)
  }

  // The box split at its commas, blanks kept so positions line up with cursorIndex
  words() {
    return this.inputTarget.value.split(",").map((word) => word.trim())
  }

  // Which of those words the cursor is in
  cursorIndex() {
    return this.inputTarget.value.slice(0, this.inputTarget.selectionStart).split(",").length - 1
  }

  // Is `word` a half-typed `tag`? A word that is already a complete tag is never half-typed.
  isPartOf(word, tag) {
    if (!word) return false
    const lower = word.toLowerCase()
    if (this.chipTargets.some((chip) => chip.dataset.tag.toLowerCase() === lower)) return false
    return tag.toLowerCase().includes(lower)
  }

  get dropdown() {
    return window.bootstrap.Dropdown.getOrCreateInstance(this.inputTarget)
  }
}
