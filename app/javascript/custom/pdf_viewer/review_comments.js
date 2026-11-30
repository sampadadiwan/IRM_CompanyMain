// Review comments (design card ③, browser half): fund-side users get Highlight and Note tools and
// WebViewer's own Comments panel; every highlight, note and reply is saved to
// DocumentCommentsController as its own XFDF snippet the moment it changes (no Save button).
// The server decides who may see / change what - the permission callback below only keeps the UI
// from offering what the server would refuse. Outside readers never load this module.
// Worked examples H14-H18, E30, E40-E44, X19 - openspec/changes/pdf-viewer-enhancements/business-rules.md

const SAVE_FAILED = "Your comment could not be saved. Reload the document and try again.";

// Text-selection popup items that create annotation kinds the server does not store (D7)
const UNSUPPORTED_TEXT_TOOLS = [
  "textUnderlineToolButton", "textSquigglyToolButton", "textStrikeoutToolButton",
  "textRedactToolButton", "linkButton"
];

// For outside readers: no way to create any annotation at all from the text popup
export function disableAnnotationCreation(instance) {
  instance.UI.disableElements([...UNSUPPORTED_TEXT_TOOLS, "textHighlightToolButton"]);
}

// Before the document loads: put Highlight + Note on the top toolbar (after the select tool) and
// show the Comments panel button. Status marks (Accepted / Rejected) are not offered (E44).
export function addReviewTools(instance) {
  instance.UI.disableElements([...UNSUPPORTED_TEXT_TOOLS, "notePopupState"]);
  instance.UI.enableElements(["toggleNotesButton", "notesPanel"]);

  instance.UI.setHeaderItems((header) => {
    const items = header.getItems();
    const tools = [
      // WebViewer names these buttons itself: highlightToolButton, stickyToolButton
      { type: "toolButton", toolName: "AnnotationCreateTextHighlight" },
      { type: "toolButton", toolName: "AnnotationCreateSticky" }
    ];
    // Just before Search, next to the Comments button they feed
    const at = items.findIndex((item) => item.dataElement === "searchButton");
    items.splice(at < 0 ? items.length : at, 0, ...tools);
    header.update(items);
  });
}

// After the document loads: who the author is, what they may change, the saved comments, and
// saving every later change.
export async function startReviewComments({ instance, url, authorKey, authorName }) {
  const { annotationManager } = instance.Core;
  const csrf = document.querySelector("meta[name='csrf-token']")?.content;

  // Authors are user ids ("u4512"), shown through a name map: two people with the same name
  // must not be able to edit each other's notes (D8, E42)
  annotationManager.setCurrentUser(authorKey);
  const authors = { [authorKey]: authorName };
  annotationManager.setAnnotationDisplayAuthorMap((key) => authors[key] || "Unknown");
  annotationManager.setPermissionCheckCallback((_author, annotation) => annotation.Author === authorKey);

  // Load what colleagues saved
  const response = await fetch(`${url}.json`, { headers: { Accept: "application/json" }, credentials: "same-origin" });
  if (!response.ok) throw new Error(`Comments could not be loaded (${response.status})`);
  const saved = await response.json();
  Object.assign(authors, saved.authors);
  for (const comment of saved.comments) {
    await annotationManager.importAnnotations(comment.xfdf);
  }

  // One request at a time, in order: a note's text arrives as a "modify" right after its "add",
  // and must not overtake it
  let queue = Promise.resolve();
  const enqueue = (work) => { queue = queue.then(work).catch(() => instance.UI.displayErrorMessage(SAVE_FAILED)); };

  // Sends one request; a refusal shows the server's reason, anything else the generic message (X19)
  const request = async (method, annotationId, body) => {
    const target = method === "POST" ? url : `${url}/${encodeURIComponent(annotationId)}`;
    const res = await fetch(target, {
      method,
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", Accept: "application/json", "X-CSRF-Token": csrf },
      body: body ? JSON.stringify(body) : undefined
    });
    if (res.ok) return;
    const error = await res.json().then((json) => json.error).catch(() => null);
    instance.UI.displayErrorMessage(error || SAVE_FAILED);
  };

  // The XFDF of exactly one annotation - the server stores one row per annotation (D6)
  const xfdfOf = (annotation) => annotationManager.exportAnnotations({ annotList: [annotation], widgets: false, links: false, fields: false });

  annotationManager.addEventListener("annotationChanged", (annotations, action, { imported }) => {
    // Comments loaded from the server are not changes
    if (imported) return;

    // Only the user's own annotations are ever sent; the server would refuse the rest
    const own = annotations.filter((annotation) => annotation.Author === authorKey);

    if (action === "add" || action === "modify") {
      own.forEach((annotation) => enqueue(async () => {
        const body = { annotation_id: annotation.Id, xfdf: await xfdfOf(annotation) };
        await request(action === "add" ? "POST" : "PATCH", annotation.Id, body);
      }));
    } else if (action === "delete") {
      // Deleting a note takes its replies with it - send only the root of each deleted thread,
      // the server deletes the thread (D9, E41)
      const deletedIds = new Set(annotations.map((annotation) => annotation.Id));
      own.filter((annotation) => !deletedIds.has(annotation.InReplyTo))
         .forEach((annotation) => enqueue(() => request("DELETE", annotation.Id)));
    }
  });
}
