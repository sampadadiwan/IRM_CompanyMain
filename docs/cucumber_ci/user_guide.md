# Cucumber CI — User Guide

> Run BDD scenarios from Claude Code — on remote servers, not your machine

## Why?

Running the full Cucumber suite locally takes 2+ hours and hogs your CPU and memory the entire time. With Cucumber CI, your scenarios run on GitHub Actions while you keep working. Claude Code handles everything — triggering, monitoring, and reporting results — all in natural language.

## Just Talk to Claude Code

**No commands to remember.** Claude Code has a built-in skill that understands cucumber requests and translates them into the right workflow triggers.

### Trigger runs

| You say | What happens |
|---------|-------------|
| "Run all KYC scenarios" | Runs `features/kyc/` with 2 workers |
| "Run the doc extractor feature" | Finds and runs the matching `.feature` file |
| "Run investor_kyc_journey with 4 workers" | Runs that specific file with 4 parallel workers |
| "Run all scenarios" | Full suite, 3 workers (~2 hours) |
| "Run @notification scenarios" | Runs only tagged scenarios |

### Check progress

| You say | What you get |
|---------|-------------|
| "How's the cucumber run going?" | Live status: total, passed, failed, time elapsed |
| "What failed?" | List of failed scenarios with error messages |
| "Give me the failures as a command" | Ready-to-paste `bundle exec cucumber` rerun command |

### Re-run failures

| You say | What happens |
|---------|-------------|
| "Re-run the failures" | Triggers a new run with only the failed scenarios |
| "Re-run failures locally" | Gives you the local `bundle exec cucumber` command |

## What runs where

|  | Your machine | GitHub Actions |
|--|-------------|---------------|
| **CPU / Memory** | Free | Cloud VM handles it |
| **Parallel workers** | 1 (unless you want to melt) | Up to 4 |
| **Environment** | Varies | Consistent every run |
| **Setup** | Manual | Automatic + cached |

## Typical run times

| Scope | Time |
|-------|------|
| Single feature file | ~3-5 min |
| KYC suite (~450 scenarios) | ~12 min |
| Full suite (all features) | ~2 hours |

Setup adds ~2 min (cached) on top. First-ever run takes ~5 min for setup.

## Setup (one-time)

Each person sets this up once. Takes about 5 minutes.

### Step 1: Get the cucumber-ci branch on your fork

The `cucumber-ci` branch is on upstream. Push it to your fork:

```bash
git fetch upstream cucumber-ci
git push origin upstream/cucumber-ci:refs/heads/cucumber-ci
```

This branch has the workflow file and test formatter. You don't need to be on this branch locally — it just needs to exist on your GitHub fork.

### Step 2: Get the Claude Code skill file

The skill file tells Claude Code how to handle cucumber requests. It needs to be on your local disk (Claude Code reads it locally, not from GitHub).

Run this once from any branch — no branch switch needed:

```bash
git checkout cucumber-ci -- .claude/skills/cucumber-ci/SKILL.md
```

The file lands in `.claude/skills/cucumber-ci/` which is gitignored, so it won't pollute your working tree. Done forever — Claude Code picks it up automatically.

### Step 3: Set up 3 secrets on your fork

Go to your fork on GitHub → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**

#### Secret 1: `RAILS_TEST_KEY`

This is the decryption key for test credentials. You already have it locally.

```bash
cat config/credentials/test.key
```

Copy the output and paste it as the secret value.

#### Secret 2: `GIST_TOKEN`

A GitHub Personal Access Token that lets the workflow write live progress updates.

1. Go to [github.com/settings/tokens](https://github.com/settings/tokens)
2. Click **Generate new token** (classic)
3. Name it something like `cucumber-ci-gist`
4. Check only the **gist** scope
5. Click **Generate token**
6. Copy the token and paste it as the secret value

> **Important:** Copy the token immediately — GitHub shows it only once.

#### Secret 3: `PROGRESS_GIST_ID`

A gist that the workflow uses to store live progress. Each person needs their own.

1. Go to [gist.github.com](https://gist.github.com)
2. Create a new gist with any filename (e.g. `cucumber_progress.json`) and any content (e.g. `{}`)
3. After creating, copy the **gist ID** from the URL:
   `https://gist.github.com/yourname/e0ee75eb52e0bf204cd8...`
   The long hex string at the end is the ID
4. Paste that ID as the secret value

### Step 4: Done

That's it. Open Claude Code on your project and say *"run KYC scenarios"*. Claude Code uses the `gh` CLI (already in your dev environment) to trigger the workflow on your fork. No plugins, no extra config.

## Testing your feature branch

To run scenarios against your in-progress work:

1. Merge your branch into `cucumber-ci` on your fork
2. Push it
3. Ask Claude Code to run the scenarios

```bash
git checkout cucumber-ci
git merge your-feature-branch
git push origin cucumber-ci
```

Or merge `upstream/main` into it to test against the latest main.

> **Your local branch doesn't matter.** You can be on any branch locally — the workflow always runs from the `cucumber-ci` branch on your GitHub fork.
