---
description: Run Cucumber scenarios on GitHub Actions and check live progress. Use when the user wants to run cucumber tests, check test status, see results, or re-run failures — all via natural language.
---

# Cucumber CI — Run & Monitor via GitHub Actions

Run Cucumber scenarios on GitHub Actions CI and monitor live progress via gist-based reporting.

## How It Works

1. Workflow runs on the `cucumber-ci` branch of `sampadadiwan/IRM_CompanyMain`
2. A `ProgressFormatter` writes JSONL events as scenarios complete
3. A background process pushes progress to a public GitHub Gist every 15 seconds
4. Claude reads the gist to show live status tables

## Triggering a Run

Translate the user's request into a `gh workflow run` command:

```bash
gh workflow run cucumber.yml -R sampadadiwan/IRM_CompanyMain --ref cucumber-ci \
  [-f features="<path>"] \
  [-f tags="<tags>"] \
  [-f workers=<1-4>] \
  [-f skip_ai=<true|false>]
```

### Mapping Natural Language → Features

| User says | Features param |
|-----------|---------------|
| "run all scenarios" | (omit — runs all) |
| "run KYC scenarios" | `-f features="features/kyc/"` |
| "run fund scenarios" | `-f features="features/funds/"` |
| "run document scenarios" | `-f features="features/documents/"` |
| "run auth scenarios" | `-f features="features/auth/"` |
| "run core scenarios" | `-f features="features/core/"` |
| "run AI scenarios" | `-f features="features/ai/" -f skip_ai=false` |
| "run the extractor indicators feature" | `-f features="features/kyc/kyc_doc_extractor_indicators.feature"` |
| "run investor KYC journey" | `-f features="features/kyc/investor_kyc_journey.feature"` |
| Specific file name | Use `find features -name "*<keyword>*"` to locate |
| "run extractor indicators and extractor agent" | `-f features="features/kyc/kyc_doc_extractor_indicators.feature features/kyc/kyc_doc_extractor_agent.feature"` |
| "run investor_kyc_journey and kyc_verification" | Find both files, pass space-separated |
| Multiple files by name | Find each file, combine: `-f features="<path1> <path2> <path3>"` |
| "run @notification scenarios" | `-f tags="@notification"` |
| "run @javascript scenarios" | `-f tags="@javascript"` |

### Feature Directories

```
features/ai/          features/documents/    features/kyc/         features/reports/
features/api/         features/funds/        features/mobile/      features/secondaries/
features/auth/        features/integrations/ features/ops/         features/security/
features/core/                               features/startups/
```

If the user names a feature you're not sure about, run:
```bash
find features -name "*<keyword>*.feature" | head -10
```

### Default Workers

- Single feature file: `workers=1`
- One directory (e.g. KYC): `workers=2`
- All scenarios: `workers=3`
- User can override with "use 4 workers"

## Checking Status

### Permanent gist URL (always shows latest run)

```
https://gist.githubusercontent.com/sampadadiwan/e0ee75eb52e0bf204cd89634e5d5e263/raw/cucumber_progress.json
```

### Fetch progress

```bash
curl -s --max-time 10 "https://gist.githubusercontent.com/sampadadiwan/e0ee75eb52e0bf204cd89634e5d5e263/raw/cucumber_progress.json"
```

Claude Code can curl this directly. Claude.ai cannot fetch it (sandbox blocks external fetch) but can read GitHub Actions job logs after a run completes.

### Also check the GitHub Actions run

```bash
# Latest run
gh run list -R sampadadiwan/IRM_CompanyMain --workflow=cucumber.yml -L 1

# Specific run status
gh run view <RUN_ID> -R sampadadiwan/IRM_CompanyMain --json status,conclusion
```

## Displaying Results

Always show results as a markdown table:

```
| # | Scenario | Status | Time |
|---|----------|--------|------|
| 1 | Extraction summary banner shows after extraction | ✅ | 6.58s |
| 2 | No extraction banner when no results exist | ✅ | 0.67s |
| 3 | Upload fails when file too large | ❌ | 2.10s |
```

Status icons: ✅ passed, ❌ failed, ⏭️ skipped, ⏳ pending/running

After the table, show summary:
```
**11/12 passed | 1 failed | Total: 42s**
```

If there are failures, show the error message and the rerun command:
```
Failed: "Upload fails when file too large"
  Error: expected 200 got 413 (Capybara::ExpectationNotMet)
  Location: features/kyc/kyc_doc_extractor.feature:85

Rerun failures:
  bundle exec cucumber features/kyc/kyc_doc_extractor.feature:85
```

## Re-running Failures

If the user says "re-run failures" or "re-run the failed ones":

1. Fetch the last gist
2. Extract failed scenario locations (`feature:line`)
3. Trigger a new run with those specific locations:
   ```bash
   gh workflow run cucumber.yml --ref cucumber-ci \
     -f features="features/kyc/foo.feature:85 features/kyc/bar.feature:42" -f workers=1
   ```

## Keeping cucumber-ci Branch Updated

If scenarios fail because of stale code, the user may need to sync:

```bash
git fetch upstream main
git checkout cucumber-ci
git merge upstream/main
git push origin cucumber-ci
```

Always ask before switching branches (per user's feedback memory).

## GitHub Secrets Required

| Secret | Purpose |
|--------|---------|
| `RAILS_TEST_KEY` | Test credentials decryption key |
| `GIST_TOKEN` | Personal access token with `gist` scope for progress reporting |
| `PROGRESS_GIST_ID` | Fixed gist ID (`e0ee75eb52e0bf204cd89634e5d5e263`) — same URL every run |

## Key Files

- `.github/workflows/cucumber.yml` — Workflow (on `cucumber-ci` branch)
- `cucumber_dashboard/progress_formatter.rb` — JSONL event formatter
- `config/cucumber.yml` — Cucumber profiles
- `config/chewy.yml` — Elasticsearch config (test reads `ELASTIC_SEARCH_URL`)
- `db/schema_test.rb` — SQLite test schema

## Caching & Performance

- **Bundle cache**: `bundler-cache: true` on `ruby/setup-ruby` — gems cached across runs
- **npm cache**: `cache: 'npm'` on `actions/setup-node` — node modules cached
- **Playwright cache**: `actions/cache@v4` on `~/.cache/ms-playwright` — browser binaries cached
- **Parallel DB setup**: All worker test databases load schema simultaneously (not sequentially)

## Dashboard Artifact

- Slug: `718a188e-0447-48b1-a1d3-073cdff32e41`
- URL: https://claude.ai/artifact/F2BQMmWVPV2pwo9p9Dj2PJ
- Uses artifact DB (not direct gist fetch — claude.ai sandbox blocks external fetch)
- Needs Claude Code as bridge to sync gist → artifact DB (write to `progress/current` and `progress/failures`)

## Known Issues

- `parallel_tests` 5.9.0 returns exit code 1 on Ruby 4.0 even when all pass — workflow checks rerun files instead
- `FailuresLogger` formatter crashes on Cucumber 12 + Ruby 4.0 — workflow uses inline options, no profiles
- Fixed gist is reused across runs (no cleanup needed) — `PROGRESS_GIST_ID` secret
