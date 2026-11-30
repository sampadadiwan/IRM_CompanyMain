// Reading timer (design card ⑥): counts whole seconds on the page in view while the browser tab is in
// front, and sends them to the reading store (DocumentPageReadsController#create) every 30 seconds and
// whenever the tab is hidden or the page is left. Responses are ignored - recording never shows the
// reader an error. Worked examples H7, E12, E25 - openspec/changes/pdf-viewer-enhancements/business-rules.md

const TICK_MS = 1000;
const SEND_EVERY_MS = 30000;

// Starts timing; returns a stop() that sends what is pending and clears the timers (Turbo navigation
// away from the page fires no pagehide, so the Stimulus controller calls it on disconnect).
// Exactly one of documentId (signed-in reader) or token (emailed-link reader) is given.
export function startReadingTimer({ documentViewer, url, documentId, token }) {
  if (!url || (!documentId && !token)) return () => {};

  // Seconds not yet sent, per page number
  let pending = {};
  let currentPage = documentViewer.getCurrentPage();
  const onPage = (pageNumber) => { currentPage = pageNumber; };
  documentViewer.addEventListener("pageNumberUpdated", onPage);

  // One second on the page in view - only while the tab is in front (E12: background time not counted)
  const tick = setInterval(() => {
    if (document.visibilityState !== "visible") return;
    pending[currentPage] = (pending[currentPage] || 0) + 1;
  }, TICK_MS);

  // The update as form data: the server caps every value (D11), so this is a report, not a claim
  const buildBody = () => {
    const body = new FormData();
    const csrf = document.querySelector("meta[name='csrf-token']")?.content;
    if (csrf) body.append("authenticity_token", csrf);
    if (documentId) body.append("document_id", documentId);
    if (token) body.append("reading_token", token);
    body.append("page_count", documentViewer.getPageCount());
    Object.entries(pending).forEach(([page, seconds]) => body.append(`reads[${page}]`, seconds));
    return body;
  };

  // Sends what is pending; a beacon survives the page being closed (E25)
  const send = (useBeacon) => {
    if (Object.keys(pending).length === 0) return;
    const body = buildBody();
    pending = {};
    if (useBeacon && navigator.sendBeacon) {
      navigator.sendBeacon(url, body);
    } else {
      fetch(url, { method: "POST", body, credentials: "same-origin", keepalive: true }).catch(() => {});
    }
  };

  const every = setInterval(() => send(false), SEND_EVERY_MS);
  const onVisibility = () => { if (document.visibilityState === "hidden") send(true); };
  const onPageHide = () => send(true);
  document.addEventListener("visibilitychange", onVisibility);
  window.addEventListener("pagehide", onPageHide);

  // stop(): flush and remove every listener and timer
  return () => {
    send(true);
    clearInterval(tick);
    clearInterval(every);
    document.removeEventListener("visibilitychange", onVisibility);
    window.removeEventListener("pagehide", onPageHide);
    documentViewer.removeEventListener("pageNumberUpdated", onPage);
  };
}
