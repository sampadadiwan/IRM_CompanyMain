// Leave guard: asks before a page with unsaved form changes is left. Every form on every page, no markup.
//
// Which forms: POST / PATCH / PUT / DELETE forms that are visible (a GET form is a search or filter, and a
// form left in a closed modal or a collapsed panel is not what the user is looking at). A form, or anything
// around it, can opt out with data-leave-guard="off" — for forms that save as you type, or that ask with a
// popup of their own (the form-type field editor).
// A link or button with data-leave-guard="off" is a step forward, not a way out: the page it opens is not asked
// about (the doc-first KYC page's "Fill Form Manually" carries the picked stakeholder on to the KYC form).
//
// "Unsaved changes": the form's values differ from a snapshot taken the moment the user first presses a key
// or the pointer inside it — so values that widgets fill in while the page sets itself up (select2, locale
// dates, the KYC form's investor fields) never count. Nothing is tracked per keystroke: the comparison runs
// only when the page is about to be left. A submit takes a fresh snapshot, so a save is never asked about.
//
// The three ways out:
//   browser Back / Forward   → our popup. Turbo's history entries belong to one document, so a Back between
//                              them fires the Navigation API's cancelable "navigate" event: we cancel it and
//                              ask. (Browsers without the Navigation API: Back is not guarded.)
//   an in-app (Turbo) link   → our popup, from turbo:before-visit
//   reload / close / URL bar → the browser's own "Changes you made may not be saved" prompt (beforeunload).
//                              Browsers show only their own text there, so no popup of ours is possible.
//
// Worked example — KYC form, steps 1 → 3 filled in, nothing saved, browser Back pressed:
//   navigate (traverse) → the form's values differ from its snapshot → Back cancelled, popup opens on step 3
//   Stay               → popup closes; still on step 3, every value still there
//   Save Draft         → the form's own Save Draft button is clicked (offered only when the form has one)
//   Leave              → the same Back is replayed, this time let through

const MODAL_ID = "leaveGuardModal"
// A form's own "save as draft" button: the popup offers Save Draft only when the form has one
const DRAFT_BUTTON = '[data-action~="click->interim-save#interim"]'

const snapshots = new WeakMap() // form → its values when the user first touched it
let bypass = false              // a confirmed Leave is under way: let everything through
let forwardUntil = 0            // a data-leave-guard="off" link/button was just clicked: its navigation goes through
let pending = null              // what the popup is holding back: { kind: "back", key } or { kind: "link", url }
let choice = null               // the popup button pressed: "leave" or "draft" (anything else = Stay)
let draftButton = null          // the dirty form's Save Draft button, while the popup is open

// ── Unsaved changes ────────────────────────────────────────────────────────────────────────────────────────

function guarded(form) {
  if (!(form instanceof HTMLFormElement) || !form.isConnected) return false
  // form.method is normalised: "get", "post" (Rails' PATCH/PUT/DELETE travel as POST) or "dialog"
  if (form.method !== "post") return false
  return !form.closest('[data-leave-guard="off"]')
}

function visible(form) {
  return form.checkVisibility ? form.checkVisibility() : form.getClientRects().length > 0
}

// Every value the form would submit, as one string; a chosen file counts by its name and size
function serialize(form) {
  const parts = []
  for (const [name, value] of new FormData(form)) {
    parts.push(`${name}=${value instanceof File ? `${value.name}:${value.size}` : value}`)
  }
  return parts.join("&")
}

// The first visible guarded form whose values moved away from its snapshot, if any
function dirtyForm() {
  for (const form of document.forms) {
    if (!snapshots.has(form) || !guarded(form) || !visible(form)) continue
    if (serialize(form) !== snapshots.get(form)) return form
  }
  return null
}

// First real touch of a form: snapshot it before the key or click changes anything.
// isTrusted keeps out the focus() / dispatched events that scripts fire while a page sets up.
function touch(event) {
  if (!event.isTrusted) return
  const target = event.target
  // A control's own .form (it may sit outside its <form>); a <form> itself has none — its .form would be a field named "form"
  const form = target instanceof HTMLFormElement ? target : (target?.form ?? target?.closest?.("form"))
  if (!guarded(form) || snapshots.has(form)) return
  snapshots.set(form, serialize(form))
}

// A form being submitted is saved: its current values become the new snapshot
function saved(form) {
  if (snapshots.has(form)) snapshots.set(form, serialize(form))
}

// Capture phase: we must see the event before it changes any value
for (const type of ["pointerdown", "keydown", "dragenter"]) document.addEventListener(type, touch, true)

// A normal submit (also Turbo's and requestSubmit()'s). Added at import, so this runs before Turbo's own
// document listener; a submit already cancelled (client-side validation failed) is not a save
document.addEventListener("submit", (event) => {
  if (!event.defaultPrevented) saved(event.target)
})

// form.submit() fires no submit event (interim-save's Save Draft / Save / Submit KYC use it): note the save,
// then submit exactly as before
const nativeSubmit = HTMLFormElement.prototype.submit
HTMLFormElement.prototype.submit = function () {
  saved(this)
  return nativeSubmit.call(this)
}

// Same page = same path and same query apart from ?tab= / &subtab= (the history entries tabs_controller adds); the hash
// is ignored. Path alone is not enough: the KYC doc-first upload screen is /investor_kycs/197/edit and the
// form it leads to is /investor_kycs/197/edit?skip_doc_first=true — Back from the form leaves the form
function samePage(url) {
  const there = new URL(url, window.location.href)
  const here = new URL(window.location.href)
  if (there.pathname !== here.pathname) return false
  for (const query of [there.searchParams, here.searchParams]) {
    query.delete("tab")
    query.delete("subtab")
    query.sort()
  }
  return there.searchParams.toString() === here.searchParams.toString()
}

// A click on a "step forward" link/button (data-leave-guard="off" on it): let the navigation it starts through.
// Time-boxed, not a flag held until the next page — a click that ends up going nowhere must not switch the
// guard off for the rest of the page. 2 s covers both a Turbo visit and a scripted location change.
document.addEventListener("click", (event) => {
  if (event.target.closest?.('a[data-leave-guard="off"], button[data-leave-guard="off"]')) forwardUntil = Date.now() + 2000
}, true)

// Nothing to ask: a confirmed Leave, or a step forward just clicked
function letThrough() {
  return bypass || Date.now() < forwardUntil
}

// ── The three ways out ─────────────────────────────────────────────────────────────────────────────────────

// 1) Browser Back / Forward between Turbo pages: cancel the traversal and ask
window.navigation?.addEventListener("navigate", (event) => {
  if (event.navigationType !== "traverse" || letThrough() || !event.cancelable) return
  // A tab switch or an #anchor: the page is not being left
  if (samePage(event.destination.url)) return
  if (!dirtyForm()) return
  event.preventDefault()
  ask({ kind: "back", key: event.destination.key })
})

// 2) An in-app link. On window, so it runs after any document listener: a page that asks with a popup of
//    its own (and cancelled the visit) is left alone
window.addEventListener("turbo:before-visit", (event) => {
  if (letThrough() || event.defaultPrevented || !dirtyForm()) return
  event.preventDefault()
  ask({ kind: "link", url: event.detail.url })
})

// 3) Reload, close tab, typed URL, non-Turbo link: the browser's own prompt
window.addEventListener("beforeunload", (event) => {
  if (letThrough() || !dirtyForm()) return
  event.preventDefault()
  event.returnValue = ""
})

// A new page (or one restored from the browser's cache): nothing held back, guard on again
// A step-forward window ends with the visit it was for: the page it opened is guarded from the start
document.addEventListener("turbo:load", () => {
  bypass = false
  forwardUntil = 0
})
window.addEventListener("pageshow", (event) => { if (event.persisted) bypass = false })

// ── Popup ──────────────────────────────────────────────────────────────────────────────────────────────────

function ask(next) {
  const fading = document.getElementById(MODAL_ID)
  // Back pressed again while the popup is still fading out (Stay clicked < 0.3 s ago): Bootstrap ignores show()
  // until the fade ends, so ask once it has — after the hidden handler below has cleared the last round
  if (fading && !fading.classList.contains("show") && fading.style.display === "block") {
    fading.addEventListener("hidden.bs.modal", () => setTimeout(() => ask(next)), { once: true })
    return
  }
  pending = next
  choice = null
  draftButton = dirtyForm()?.querySelector(DRAFT_BUTTON) || null
  const modal = modalElement()
  // Save Draft (card and button) only when the form has a Save Draft of its own
  modal.querySelectorAll("[data-leave-guard-draft]").forEach((el) => { el.hidden = !draftButton })
  window.bootstrap.Modal.getOrCreateInstance(modal).show()
}

// Leave / Save Draft: note the choice and close; the action runs once the popup has gone (closed below),
// so a page Turbo caches on the way out never has the popup or its backdrop in it
document.addEventListener("click", (event) => {
  const button = event.target.closest?.(`#${MODAL_ID} [data-leave-guard-choice]`)
  if (!button) return
  choice = button.dataset.leaveGuardChoice
  window.bootstrap.Modal.getOrCreateInstance(document.getElementById(MODAL_ID)).hide()
})

// Delegated (Bootstrap's events bubble): a copy of the popup restored from Turbo's cache has no listeners
document.addEventListener("hidden.bs.modal", (event) => {
  if (event.target.id !== MODAL_ID) return
  const [picked, held, draft] = [choice, pending, draftButton]
  choice = pending = draftButton = null

  if (picked === "draft") {
    // The form's own Save Draft: it saves, and the saved page loads as it always has
    draft?.click()
  } else if (picked === "leave") {
    // Finish what the user started, this time let through
    bypass = true
    if (held?.kind === "back") window.navigation.traverseTo(held.key).finished.catch(() => { bypass = false })
    else if (held?.kind === "link") window.Turbo.visit(held.url)
  }
  // Stay (button, ×, Esc, backdrop): nothing to do — the page never moved
})

// Built once per page, in <body>, with the shared "action summary" look (custom/action_summary_modal.scss)
function modalElement() {
  const existing = document.getElementById(MODAL_ID)
  if (existing) return existing

  const wrapper = document.createElement("div")
  wrapper.innerHTML = `
    <div class="modal fade" id="${MODAL_ID}" tabindex="-1" aria-labelledby="${MODAL_ID}Label" aria-hidden="true"
         data-testid="leave-guard-modal">
      <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">
          <div class="modal-header">
            <h5 class="modal-title" id="${MODAL_ID}Label">
              <i class="ti ti-alert-triangle me-1" aria-hidden="true"></i>Leave this page?
            </h5>
            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"></button>
          </div>
          <div class="modal-body">
            <div class="action-summary__intro">
              <div class="fw-bold text-dark">Unsaved changes</div>
              <div class="text-muted">Some of what you entered on this page has not been saved yet.</div>
            </div>
            <div class="action-summary__list mb-0">
              <div class="action-summary__item action-summary__item--red">
                <span class="action-summary__icon"><i class="ti ti-trash"></i></span>
                <div>
                  <div class="action-summary__title">Leave without saving: changes are lost</div>
                  <div class="action-summary__desc">Anything entered since the page was opened or last saved is not kept.</div>
                </div>
              </div>
              <div class="action-summary__item action-summary__item--green" data-leave-guard-draft>
                <span class="action-summary__icon"><i class="ti ti-device-floppy"></i></span>
                <div>
                  <div class="action-summary__title">Save Draft: changes are kept</div>
                  <div class="action-summary__desc">Your entries are saved as a draft, so you can come back and finish later.</div>
                </div>
              </div>
              <div class="action-summary__item action-summary__item--blue">
                <span class="action-summary__icon"><i class="ti ti-arrow-back-up"></i></span>
                <div>
                  <div class="action-summary__title">Stay: carry on where you were</div>
                  <div class="action-summary__desc">The popup closes and you are back where you were, nothing lost.</div>
                </div>
              </div>
            </div>
          </div>
          <div class="modal-footer">
            <button type="button" class="btn btn-outline-secondary" data-bs-dismiss="modal">Stay on this page</button>
            <button type="button" class="btn btn-outline-primary" data-leave-guard-draft data-leave-guard-choice="draft"
                    data-testid="leave-guard-save-draft"><i class="ti ti-device-floppy me-1"></i>Save Draft</button>
            <button type="button" class="btn btn-outline-danger" data-leave-guard-choice="leave"
                    data-testid="leave-guard-leave">Leave without saving</button>
          </div>
        </div>
      </div>
    </div>`
  const modal = wrapper.firstElementChild
  document.body.appendChild(modal)
  return modal
}
