module NotesHelper
  # The note form opens as a popup when loaded into a list's "new_note" frame
  # (layouts/_frame_popup via notes/new + notes/edit). A save that fails
  # validation comes back from the popup's body frame ("new_note_body") and must
  # stay a popup too. The standalone /notes/new and /notes/:id/edit pages, and
  # the Quick Capture popup, are not frame requests and keep their own layout.
  def note_form_in_popup?
    turbo_frame_request_id.in?(%w[new_note new_note_body])
  end

  # Edit on a notes list row: NotePolicy#edit? (-> update? -> create?). For a
  # non-admin that asks the owner's policy, which queries — so the answer is
  # memoised per (owner, author-is-me) rather than re-run for every row of a
  # list that mostly shares one owner. A company admin passes on the role alone.
  def note_editable?(note)
    @note_editable ||= {}
    key = [note.entity_id, note.owner_type, note.owner_id, note.user_id == current_user.id]
    return @note_editable[key] if @note_editable.key?(key)

    @note_editable[key] = policy(note).edit?
  end
end
