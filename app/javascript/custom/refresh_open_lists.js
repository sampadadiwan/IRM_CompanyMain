// After a task, note, event or document is added from a popup (Quick Capture, or the full event popup opened
// outside the calendar), redraw the lists of that kind already on the page, so the new item shows
// up where the user is looking and not only in the Quick view sidebar.
//
// The server can't know which lists the page shows (the /tasks page, a fund's Calendar tab, the
// dashboard's "My tasks" widget...), so the page refreshes its own turbo frames. Only the frames
// are fetched again: the page alert ("Task added to Alpha AIF I · View") stays on screen.
//
// Called by event_modal_controller#submitEnd for a form marked data-refresh-lists="task|note|event|document".
// Worked examples (features/core/quick_capture_live_refresh.feature): H26 the /tasks list and its stat
// cards, H27 the /notes list (both frames the page itself: no src), H28 a fund's Calendar tab (a
// lazy frame with its own src).

// The frames that list each kind of item
const LIST_FRAMES = {
  // tasks_frame: the /tasks page, the dashboard widget, deal tabs. task_list: the Tasks tab on
  // investor / contact / deal investor pages (H29) - and also the inner frame of tasks/_index, which
  // inside a tasks_frame is skipped below. tasks_stats: the /tasks page's stat cards, outside
  // tasks_frame - they must move with the list (an Incomplete card that misses the new task would
  // disagree with it)
  task: "turbo-frame#tasks_frame, turbo-frame#task_list, turbo-frame#tasks_stats",
  // notes_frame, or notes_frame_<widget id> on a dashboard (ReportsHelper#with_frame)
  note: "turbo-frame[id^='notes_frame']",
  event: "turbo-frame#events_calendar",
  // documents_tree_frame: a record page's Documents tab with its folder tree (the documents_frame inside it is
  // redrawn with it), or ..._<id> on a dashboard. documents_frame alone: an approval's tab. The last two: tabs
  // that show a plain list (remittance; KYC, commitment, portfolio investment, KPI report, deal investor)
  document: "turbo-frame[id^='documents_tree_frame'], turbo-frame[id^='documents_frame'], turbo-frame#remittance_documents_frame, turbo-frame#record_documents_frame",
}

export function refreshOpenLists(kind) {
  const selector = LIST_FRAMES[kind]
  if (!selector) return

  const frames = Array.from(document.querySelectorAll(selector))
  frames
    // A matching frame rendered inside another one is redrawn with its outer frame
    .filter(frame => !frames.some(other => other !== frame && other.contains(frame)))
    .forEach(refreshFrame)
}

function refreshFrame(frame) {
  const src = frame.getAttribute("src")

  if (!src) {
    // H26, H27 — the frame is the page's own list (the /tasks, /notes or /events page): fetch the page's
    // current URL, which carries its filters, search and the calendar's period
    frame.src = window.location.href
    return
  }

  // A lazy tab never opened yet: nothing on screen to update, and it loads fresh when opened
  if (frame.getAttribute("loading") === "lazy" && !frame.hasAttribute("complete") && !isVisible(frame)) return

  // H28 — Turbo ignores a src reload on a lazy frame it did not load itself (one re-created by
  // custom/turbo_handler.js for pagination - see task_filter_controller.js); eager is right
  // anyway now, the frame has been shown
  frame.setAttribute("loading", "eager")
  frame.reload()
}

function isVisible(element) {
  return element.checkVisibility ? element.checkVisibility() : element.offsetParent !== null
}
