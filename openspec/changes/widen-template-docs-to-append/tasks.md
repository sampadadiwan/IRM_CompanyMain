# Tasks

> **Phase gate:** each numbered group below is a phase. A phase ends with three tasks, in order:
> (a) **UI review**; (b) **N+1 check** under Prosopite; (c) the phase's Cucumber features green.
> Do not start the next phase until all three pass.

## 0. Branch

- [x] 0.1 With the user's go-ahead on the uncommitted work on `portfolio-report-date-formatting` (commit or stash; no worktree), `git fetch origin main` and create `widen-template-docs-to-append` from `origin/main`; verify `git log -1` shows the latest main commit and this change's `openspec/changes/widen-template-docs-to-append/` is present.

## 1. Widen the column and validate its length

- [x] 1.1 Read-only: on dev MySQL run `SHOW FULL COLUMNS FROM documents LIKE 'template_docs_to_append'` and note type/collation/null; ask the user to run the same on prod and confirm the collation matches (lld.md [Schema Detail](lld.md#schema-detail)). Verify: both outputs recorded in design.md's "Changed during the build" table if they differ.
- [x] 1.2 Add `db/migrate/<ts>_widen_documents_template_docs_to_append.rb` with `up` → `change_column :documents, :template_docs_to_append, :string, limit: 2000` and `down` → `limit: 255` (lld.md Schema Detail). Verify: after the user's go-ahead to migrate dev, `bin/rails db:migrate` succeeds and `SHOW COLUMNS` shows `varchar(2000)` with the same collation/null/default as 1.1.
- [x] 1.3 Update `db/schema.rb` (from the migration) and `db/schema_test.rb` by hand to `t.string "template_docs_to_append", limit: 2000`. Verify: `git diff db/schema*.rb` shows only that line and the schema version; then `RAILS_ENV=test TEST_ENV_NUMBER=<N> bin/rails db:test:load_schema` for the N used in 1.6.
- [x] 1.4 In `Document` add `TEMPLATE_DOCS_TO_APPEND_MAX = 2000` and `validates :template_docs_to_append, length: { maximum: TEMPLATE_DOCS_TO_APPEND_MAX }` next to the `tag_list` validation, with a comment `# H1, E1 allowed up to 2000; X1 over 2000 refused` (lld.md [Method Contracts](lld.md#method-contracts)). Verify: `bin/rails runner` on dev — `Document.new(template_docs_to_append: "a"*2001).tap(&:valid?).errors[:template_docs_to_append]` returns `["is too long (maximum is 2000 characters)"]`.
- [x] 1.5 In `documents/_form.html.erb` add `maxlength: Document::TEMPLATE_DOCS_TO_APPEND_MAX` to the `template_docs_to_append` text_field (comment `# E3`). Verify: the edit page's input has `maxlength="2000"`.
- [x] 1.6 Confirm `features/documents/template_docs_to_append.feature` and `features/step_definitions/documents/template_docs_to_append_steps.rb` don't exist, then write them covering H1, E1, E2, E3, X1 (one scenario each, `# <ID> — ...` comment above each; header links to design.md#worked-examples), reusing `I edit the document` / `I open the show page of the document` (lld.md [Test Plumbing](lld.md#test-plumbing)).
- [x] 1.7 UI review: screenshot the document form's Template section and the template page with a 310-char list beside the current screens; only the input limit and the longer list should differ.
- [x] 1.8 N+1 check: no new queries, so run `PROSOPITE=1 TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/documents/template_docs_to_append.feature` (truncate `log/prosopite.log` first; never commit it) and confirm nothing is reported for this change.
- [x] 1.9 Run `TEST_ENV_NUMBER=<N> bundle exec cucumber features/documents/template_docs_to_append.feature` (single worker; wait on its PID) until green. Then run the existing append scenario `features/documents/doc_gen_commitment_agreements.feature:<line of the "image doc" scenario>` green to confirm generation is unchanged.

## 2. Whole-change checks

- [x] 2.1 Coverage: the IDs H1, E1, E2, E3, X1 in design.md each have exactly one `# <ID> —` scenario in features/, and no other new ID comment exists.
- [x] 2.2 Security checklist: each of the 24 rows in design.md's Security table holds as written (all N/A or unchanged except 12 and 16; 16 is X1); `bundle exec brakeman` and `bundle exec bundle-audit check` clean for the change; `bundle exec rubocop` clean on `document.rb` and the migration.
- [x] 2.3 Post-deploy steps: write `post_deploy_steps/widen-template-docs-to-append.md` with `None — the migration runs with the deploy; no flags, tasks or data fixes`; run `bin/rails post_deploy:lint` and `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/core/post_deploy_steps.feature` green.
- [ ] 2.4 (QA, not the apply agent) Run qa-checklist.md on a deployed staging build and record the sign-off.
