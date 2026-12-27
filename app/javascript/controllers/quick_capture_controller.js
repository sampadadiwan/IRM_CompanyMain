import { Controller } from "@hotwired/stimulus"

// The Quick Capture popup (app/packs/core/quick_capture/views/quick_captures/new.html.erb;
// openspec/changes/quick-capture-notes-tasks-events/design.md card ③).
//
// - tabs: one form per kind of item (Task, Note, Event, Document); switching carries the typed text across
//   (H6; into an event's title cut to its 100 characters, E10)
// - the linked record: the Linked to menu → a breadcrumb record (H5) or "Just for me" (H10);
//   every tab's form gets the same owner. On a contact's page the task / note is also "with" that
//   contact (H30, H31); changing the record drops the contact (E23)
// - due-date chips Today / Tomorrow / Next week fill the task's locale date field (H7, E16)
// - Document: an empty Name is filled from the chosen file; the Add button waits for the upload; the
//   folder picker belongs to the linked record, so it reloads when that changes
// - Ctrl/⌘+Enter saves the open tab (H1, H2, H3); the popup shell (event_modal_controller) closes on success
// - "More options" opens the open tab's full form with what was typed so far (H8, H17); for an
//   event, the full event popup in the same frame
//
// Labels are set with textContent only - record names are user-typed (E9).

// Fields each tab carries to its full form on "More options"
const MORE_OPTIONS_FIELDS = {
  task: ["details", "due_date", "assigned_to_id", "owner_type", "owner_id", "touch_point_id"],
  note: ["details", "on", "tags", "owner_type", "owner_id", "touch_point_id"],
  // The file can't travel in a link: it is chosen again on the full form
  document: ["name", "tag_list", "folder_id", "entity_id", "owner_type", "owner_id"],
}

export default class extends Controller {
  static targets = ["ownerType", "ownerId", "chipLabel", "form", "tabButton", "refusal", "touchPoint", "touchPointLabel",
                    "documentName", "folder", "sharedNote"]
  static values = { tab: String, personalLabel: String, newUrls: Object, documentTargetUrl: String }

  // Listen on the whole popup, not just the forms: Bootstrap gives the focus to the popup frame
  // itself when it opens, so a Ctrl+Enter pressed before clicking anywhere would miss them (X4)
  connect() {
    this.popup = this.element.closest(".modal") || this.element
    this.onKeydown = event => this.submitShortcut(event)
    // Once the popup is on screen, put the cursor in the open tab's text box so the user can type
    this.onShown = () => this.focusEditor()
    this.popup.addEventListener("keydown", this.onKeydown)
    this.popup.addEventListener("shown.bs.modal", this.onShown)
    // On a slow first load the popup can be on screen before this controller is: "shown" has been and gone
    if (this.popup.classList.contains("show")) this.focusEditor()
  }

  disconnect() {
    this.popup?.removeEventListener("keydown", this.onKeydown)
    this.popup?.removeEventListener("shown.bs.modal", this.onShown)
  }

  // ---- Tabs ---------------------------------------------------------------------

  activeForm() {
    return this.formTargets.find(form => form.dataset.tab === this.tabValue)
  }

  editorIn(form) {
    return form?.querySelector("trix-editor")
  }

  // The event tab's title box (the other tabs have a rich-text editor)
  titleIn(form) {
    return form?.querySelector("input[name='event[title]']")
  }

  // What the open tab holds, as HTML (for an editor) and as plain text (for a title)
  typedIn(form) {
    const editor = this.editorIn(form)
    if (editor) return { html: editor.value || "", text: editor.editor.getDocument().toString().trim() }
    const text = (this.titleIn(form)?.value || "").trim()
    return { html: "", text }
  }

  focusEditor() {
    const form = this.activeForm()
    // E12 — the user may already be typing (clicked in before the fade-in ended): re-focusing then
    // would move their cursor mid-word
    if (form?.contains(document.activeElement)) return
    // The Document tab starts at its Choose file button (Uppy's), or the name box before Uppy has drawn it
    ;(this.editorIn(form) || this.titleIn(form) || form?.querySelector(".uppy-FileInput-btn, input[name='document[name]']"))?.focus()
  }

  // H6 — show another tab; what was typed moves with the user (pressed Alt+T but meant Alt+N)
  switchTab(event) {
    const tab = event.params.tab
    if (tab === this.tabValue) return

    const typed = this.typedIn(this.activeForm())
    this.clearRefusal()
    this.tabValue = tab
    this.formTargets.forEach(form => form.classList.toggle("d-none", form.dataset.tab !== tab))
    this.tabButtonTargets.forEach(button => {
      const on = button.dataset.tab === tab
      button.classList.toggle("active", on)
      button.setAttribute("aria-selected", on ? "true" : "false")
    })

    const form = this.activeForm()
    const editor = this.editorIn(form)
    const title = this.titleIn(form)
    if (editor && typed.text) {
      // Trix's own API, so its hidden input (what is submitted) follows along; from an event's
      // title there is only plain text, inserted as text (never as HTML)
      if (typed.html) {
        editor.editor.loadHTML(typed.html)
      } else {
        editor.editor.loadHTML("")
        editor.editor.insertString(typed.text)
      }
    } else if (title && typed.text) {
      // E10 — an event title holds 100 characters
      title.value = typed.text.slice(0, 100)
    }
    this.focusEditor()
  }

  // H20 — after a tag is picked its menu item hides, which would drop the focus out of the popup
  // (and Ctrl+Enter with it): put the cursor back in the Tags box
  focusTags() {
    this.activeForm()?.querySelector("input[name$='[tags]']")?.focus()
  }

  // ---- Linked record ----------------------------------------------------------

  // H5 — switch to another record of the page's breadcrumb trail
  chooseOwner(event) {
    const { type, id, label } = event.params
    this.setOwner(type, String(id), label)
  }

  // H10 — no record: a personal item (the create actions turn owner User into the current user)
  clearOwner() {
    this.setOwner("User", "", this.personalLabelValue)
  }

  setOwner(type, id, label) {
    this.clearRefusal()
    // Every tab's form, so switching tabs keeps the same record. "Just for me" differs per form:
    // the author for a task or note ("User"), the firm calendar for an event ("" - data-personal-type)
    this.ownerTypeTargets.forEach(el => { el.value = type === "User" ? (el.dataset.personalType ?? "User") : type })
    this.ownerIdTargets.forEach(el => { el.value = id })
    this.chipLabelTarget.textContent = label
    // E23 — a contact (touch point) is a person at the page's LP only: on any other record, or
    // "Just for me", the item is no longer "with" them
    this.touchPointTargets.forEach(el => el.remove())
    this.touchPointLabelTargets.forEach(el => el.remove())
    this.loadDocumentTarget(type === "User" ? "" : type, id)
  }

  // ---- Document -----------------------------------------------------------------

  // The Document tab's folders, sharing notes and suggested names for the record now linked. A lazy
  // frame: while another tab is open it waits until the Document tab is shown
  loadDocumentTarget(type, id) {
    const frame = this.element.querySelector("turbo-frame#quick_capture_document_target")
    if (!frame) return
    // The old record's folder must not be sent with the new record, even if the save beats the reload
    frame.replaceChildren()
    const url = new URL(this.documentTargetUrlValue, window.location.origin)
    url.searchParams.set("owner_type", type)
    url.searchParams.set("owner_id", id)
    frame.src = url.pathname + url.search
  }

  // The file is on its way up: saving now would save no file
  uploadStarted() {
    this.documentSubmit().disabled = true
  }

  uploadFinished(event) {
    this.documentSubmit().disabled = false
    // "LPAC minutes.pdf" → "LPAC minutes", unless the user has named it; a second file renames it too
    const name = event.detail.file.name.replace(/\.[^.]+$/, "")
    const box = this.documentNameTarget
    if (!box.value.trim() || box.value === this.nameFromFile) box.value = name
    this.nameFromFile = name
    // The file dialog left the focus nowhere useful: Ctrl+Enter must reach the popup. But not while the
    // user is typing in another box (Tags, say): their next letters would land in the name (as E12)
    const typing = document.activeElement?.matches("input, textarea, select") && this.activeForm()?.contains(document.activeElement)
    if (!typing) box.focus()
  }

  uploadFailed() {
    this.documentSubmit().disabled = false
  }

  documentSubmit() {
    return this.formTargets.find(form => form.dataset.tab === "document").querySelector("button[type=submit]")
  }

  // Say so when the folder picked is one stakeholders can see
  folderChanged() {
    const shared = this.folderTarget.selectedOptions[0]?.dataset.shared === "true"
    this.sharedNoteTarget.classList.toggle("d-none", !shared)
  }

  // A refusal is about the record that was linked at the time - drop it once that changes
  clearRefusal() {
    if (this.hasRefusalTarget) this.refusalTarget.replaceChildren()
  }

  // ---- Due date ---------------------------------------------------------------

  // H7, E16 — fill the date field through its own picker input, so the locale-date controller
  // writes both the visible locale text and the hidden ISO value it submits
  pickDue(event) {
    const picker = this.element.querySelector("#quick_capture_task_fields [data-locale-date-target='picker']")
    if (!picker) return
    picker.value = this.isoDate(this.dueFor(event.params.chip))
    picker.dispatchEvent(new Event("change", { bubbles: true }))
    // Show which chip is in effect
    event.currentTarget.parentElement.querySelectorAll(".btn").forEach(btn => btn.classList.remove("active"))
    event.currentTarget.classList.add("active")
  }

  // Today, tomorrow, or Monday of next week (a Friday's "Next week" is three days on)
  dueFor(chip) {
    const date = new Date()
    if (chip === "tomorrow") date.setDate(date.getDate() + 1)
    if (chip === "next_week") date.setDate(date.getDate() + (((8 - date.getDay()) % 7) || 7))
    return date
  }

  // The browser's local calendar day as YYYY-MM-DD (toISOString would shift it to UTC)
  isoDate(date) {
    const pad = n => String(n).padStart(2, "0")
    return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
  }

  // ---- Save / more options -------------------------------------------------------

  // H1, H2 — Ctrl+Enter (⌘+Enter on a Mac) saves the open tab from anywhere in the popup
  submitShortcut(event) {
    if (event.key !== "Enter" || !(event.ctrlKey || event.metaKey)) return
    event.preventDefault()
    const form = this.activeForm()
    const submit = form?.querySelector("button[type=submit]")
    // E12 — a second Ctrl+Enter while the first save is under way does nothing
    if (!submit || submit.disabled || this.submitting) return
    this.submitting = true
    // Trix copies keystrokes into the form's hidden input on its next frame: a Ctrl+Enter pressed
    // right after the last letter would otherwise send the text minus its tail ("Only once p")
    requestAnimationFrame(() => requestAnimationFrame(() => {
      this.submitting = false
      // requestSubmit respects the button's disabled-while-submitting state (turbo_submits_with)
      if (!submit.disabled) form.requestSubmit(submit)
    }))
  }

  // H8 — the open tab's full form, pre-filled with what was typed and the linked record
  moreOptions(event) {
    event.preventDefault()
    const tab = this.tabValue
    if (tab === "event") return this.moreEventOptions()
    const data = new FormData(this.activeForm())
    const url = new URL(this.newUrlsValue[tab], window.location.origin)
    MORE_OPTIONS_FIELDS[tab].forEach(field => {
      const value = data.get(`${tab}[${field}]`)
      if (value) url.searchParams.set(`${tab}[${field}]`, value)
    })
    // Tells the document form to keep the folder picked here (documents/_form)
    if (tab === "document") url.searchParams.set("source", "quick_capture")
    // Leave the popup before navigating, so Turbo does not cache the page with it open
    window.bootstrap?.Modal.getInstance(this.popup)?.hide()
    window.Turbo.visit(url.pathname + url.search)
  }

  // The full event popup ("New event": attendees, reminders, description) in the same frame,
  // with the title, day and hour typed so far and the linked record
  moreEventOptions() {
    const data = new FormData(this.activeForm())
    const url = new URL(this.newUrlsValue.event, window.location.origin)
    const set = (key, value) => { if (value) url.searchParams.set(key, value) }
    set("owner_type", data.get("event[owner_type]"))
    set("owner_id", data.get("event[owner_id]"))
    set("title", data.get("event[title]"))
    set("date", data.get("event[start_date]"))
    set("time_slot", (data.get("event[start_clock]") || "").split(":")[0])
    // The checkbox sends a hidden "0" before its "1"
    set("all_day", data.getAll("event[all_day]").includes("1") ? "1" : "")
    url.searchParams.set("source", "quick_capture")
    // EventsController#new answers inside the frame; event_modal_controller swaps the popups
    this.element.closest("turbo-frame").src = url.pathname + url.search
  }
}
