# File Upload UX Improvements — Tasks

> **Companion documents:** [Design](design.md) · [LLD](lld.md) · [QA Checklist](qa-checklist.md) · [Spec](specs/)

---

## 1. Core Implementation

- [x] 1.1 Modify `single_upload_controller.js`: add `fileInfo`, `fileName`, `fileSize`, `destroyFlag` targets; store `originalRequired` in `connect()`; populate file info on `upload-success`; suppress `thumbnail:generated`; enforce single file on `file-added`; add `removeFile(event)` action and `_formatSize(bytes)` helper — verify by checking JS syntax with `node -c` ([LLD: Method Contracts](lld.md#method-contracts))
- [x] 1.2 Modify `_file.html.erb`: remove inline filename from label; replace image preview with hidden target; add file info `<span>` with filename/size/cross inline; add `_destroy` hidden field; add Complete badge for persisted docs — verify by checking ERB syntax ([LLD: File Map](lld.md#file-map))
- [ ] 1.3 UI review — open KYC new form, KYC edit form, secondaries offer form, and KPI report form; compare each file upload field against the design's [What users see](design.md#what-users-see) section; verify: filename appears inline after upload, ✕ cross removes file, re-upload replaces, existing files show clickable link + ✓ badge; fix any visual differences
- [ ] 1.4 N+1 check — run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/file_upload_feedback.feature` after feature file is written; check `log/prosopite.log` for N+1 queries in the change's code
- [ ] 1.5 Write `features/misc/file_upload_feedback.feature` covering H1 (upload shows filename), H2 (edit shows existing file), H3 (re-upload replaces), H4 (remove clears), E1 (remove restores required), E2 (remove optional), E3 (remove persisted doc), E4 (special characters safe), E5 (independent fields), X1 (upload fails); write step definitions in `features/step_definitions/misc/file_upload_feedback_steps.rb`; run `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/misc/file_upload_feedback.feature` until green

## 2. Final Checks

- [ ] 2.1 Security checklist — verify: no `innerHTML` or `raw` on user data; `textContent` used for filenames; `_destroy` only set when `data-document-id` present; file URLs from Shrine only ([LLD: Security Detail](lld.md#security-detail))
- [ ] 2.2 Run QA checklist on deployed build — follow [qa-checklist.md](qa-checklist.md) end to end; record sign-off
