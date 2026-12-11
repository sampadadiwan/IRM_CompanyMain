import {Turbo} from '@hotwired/turbo-rails'

const adapter = Turbo.navigator.delegate.adapter;

// The waiting tile (Turbo's progress bar, styled in custom/content_loading.scss) shown at once, without Turbo's
// 500ms delay: a header sort usually answers in 0.6-0.9s, so with the delay the tile never showed, or only
// flickered as the table was replaced. Used for clicks the user is watching (sorts, paging in a fund tab)
export function showWaitingTileNow() {
  adapter.progressBar.setValue(0);
  adapter.showProgressBar();
}

// Tile off (also cancels a delayed one that hasn't appeared yet)
export function hideWaitingTile() {
  adapter.formSubmissionFinished();
}

// The frame a table-header sort link was just clicked for (Ransack gives those links the `sort_link` class).
// A sort inside a lazy fund tab never gets here: custom/turbo_handler.js takes that click over and shows the
// tile itself. This covers list pages where Turbo loads the frame (e.g. /capital_commitments)
let sortFrameId = null;

document.addEventListener('click', function(event) {
  if (!(event.target instanceof Element)) return;

  const link = event.target.closest('a.sort_link[data-turbo-frame]');
  if (link) sortFrameId = link.getAttribute('data-turbo-frame');
});

document.addEventListener('turbo:before-fetch-request', function(event){
  const target = event.target;
  if (!(target instanceof HTMLElement)) return;

  if (target.getAttribute('data-turbo-action') === 'advance') {
    adapter.formSubmissionStarted(this)
  } else if (sortFrameId && target.tagName === 'TURBO-FRAME' && target.id === sortFrameId) {
    // A header sort: the waiting tile at once; before-fetch-response below takes it down
    sortFrameId = null;
    showWaitingTileNow();
  }
});

document.addEventListener('turbo:before-fetch-response', function(event) {
  adapter.formSubmissionFinished(this);
});

// A request that never got an answer (network down) fires no before-fetch-response: take the tile down here
document.addEventListener('turbo:fetch-request-error', function(event) {
  adapter.formSubmissionFinished(this);
});
