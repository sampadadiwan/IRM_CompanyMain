# Run the whole gold set: a note for whoever runs it next

**The job:** ask all 975 questions, mark the answers, bring the scores into the gold set page, write the report. Claude Sonnet plays Jarvis, Claude Opus marks, both on the Claude plan signed in on your computer. **Nothing goes to Gemini.**

```mermaid
flowchart LR
    A["1. Check"] --> B["2. Ask and mark<br/>ask.rb"]
    B --> C{"All marked?"}
    C -- "no: same command again" --> B
    C -- yes --> D["3. Scores and page<br/>scores.rb"]
    D --> E["4. Every answer<br/>report.rb"]
    E --> F["5. Findings<br/>by hand"]
    F --> G["6. Tell the owner"]
```

| Word | Meaning |
|---|---|
| Gold set | 1,020 questions in `config/jarvis/gold/items/`. 980 are ready; 975 of those are asked. G606 to G610 have no firm, so they are not |
| Sitting | A question and its follow-ups, asked in one conversation |
| Run folder | `tmp/jarvis_gold/NAME`: answers, lookups and marks. Not in git |
| Main point right | Was the thing asked for right? Yes or no |
| Backed | Can everything said be traced to a lookup? Yes, no or can't tell |

## Rules

1. **Start only when the owner asks for the run.** It uses a lot of the Claude plan.
2. Sonnet plays Jarvis, never Opus. Those are the defaults: do not set `MODEL` or `JUDGE`.
3. No edits to app code, lookup descriptions or question files while it runs, and no Cucumber run at the same time.
4. Never edit a score, a mark or an answer by hand. Never change a right answer to fit what Jarvis said.
5. Do not commit, push or deploy unless the owner asks.
6. Stop only programs you started.

## What your computer needs

| Needed | Why |
|---|---|
| The app running from this repo in development, with its database and services | The lookups read your local records. A deployed server is never used |
| Claude Code signed in to a Claude plan (`claude` on the command line) | It plays Jarvis and marks |
| The firms **Demo Capital 1** (775 questions) and **Banyan Ridge Capital** (200), with the same records the answers were worked out from | A different record makes a right answer look wrong |

**The firms are not in git.** `irm:seed_demo_entity` ([how](../../../engineering/demo_entity.md)) builds a firm of this kind, but both firms had records added since, and nobody has checked that a fresh build gives the same answers. If you don't have them, ask the owner before running. Check:

```bash
bin/rails runner 'puts "FIRMS #{Entity.where(name: ["Demo Capital 1", "Banyan Ridge Capital"]).pluck(:name).sort.join(", ")}"' 2>/dev/null | grep '^FIRMS'
```

Both names must be there. `check.rb` below then compares some of the figures with your records, but **skips a firm you don't have without saying so**.

## 1. Check first

Run everything from the top folder of the repo, on `main`. Pick one new `NAME` and keep it throughout.

```bash
T=.claude/skills/jarvis-gold-set/tools
NAME=full_2026-12-29
git status --short
bin/rails runner $T/check.rb 2>/dev/null | grep -a '^CHECK'
mkdir -p tmp/jarvis_gold/$NAME
cp docs/modules/ai/jarvis/evaluation_runs/latest_scores.json tmp/jarvis_gold/$NAME/scores_before.json
```

- `LOOK` on G538 and G556 is known and harmless. Sort out any other `LOOK` before starting: "figures gone stale" means your records differ from the answers.
- The copy of the scores is your "before". Take it once, before the first `scores.rb`.
- `ANTHROPIC_API_KEY` and `ANTHROPIC_AUTH_TOKEN` must not be set. The script refuses to start, because the run would be billed.

## 2. Ask and mark

One command does both. Run it **in the background**: it takes longer than a foreground command is allowed.

```bash
AS_OF=2026-12-27 ruby $T/ask.rb tmp/jarvis_gold/$NAME all >> tmp/jarvis_gold/$NAME/run.log 2>&1
```

- **Keep `AS_OF=2026-12-27`**, whatever today is. The right answers were worked out for that day, and "days late" moves with the date.
- It asks 6 sittings at once. If the plan's limit comes quickly or the computer is busy, add `AT_ONCE=4`.
- It adds four kinds of mark in turn: score with its cause, main point right, backed, then a second look at each "not backed".

**What to expect:** on 27 December, 617 questions took about 26 minutes to ask, with marking on top. Priced as if by the API, recent runs came to about $0.20 a question, so roughly $200 for all. It is taken from the plan, not billed.

### Is it finished?

```bash
tail -30 tmp/jarvis_gold/$NAME/run.log
ruby -rjson -e 'd=ARGV[0]; a=Dir["#{d}/answers/*.json"]; m=Dir["#{d}/marks/*.json"].map{|f|JSON.parse(File.read(f))}
puts "answers #{a.size}, marks #{m.size}, without main point #{m.count{|x|!x.key?("main_right")}}, without backed #{m.count{|x|!x.key?("backed")}}"
old=a.select{|f| k=f.sub("/answers/","/marks/"); File.exist?(k) && File.mtime(k)<File.mtime(f)}.map{|f|File.basename(f,".json")}
puts "marked before their newest answer: #{old.empty? ? "none" : old.join(",")}"' tmp/jarvis_gold/$NAME
```

Finished means **975 answers, 975 marks, and 0, 0, none** for the rest.

| You see | Do |
|---|---|
| `STOPPED: … limit` | Wait for the plan's reset, then run the same command. It goes on where it left off |
| Answers missing, no `STOPPED` | The same command again. It asks only sittings that aren't complete |
| Marks missing | The same command with `MARK_ONLY=1` in front. It asks nothing. A batch now and then comes back unreadable |
| "Marked before their newest answer" | Delete those questions' files in this run's `marks/` folder only, then `MARK_ONLY=1` |
| `the lookup server did not start` | Read `server.log` in the run folder. If the port is taken, add `PORT=38957` |
| Still missing after three tries | Go on, and name those questions in the report |

## 3. Scores and the gold set page

```bash
ruby $T/scores.rb
```

This one command updates both files. **Never edit either by hand.**

| File | What changes |
|---|---|
| `docs/modules/ai/jarvis/evaluation_runs/latest_scores.json` | The newest score, cause, reason, main point and backed for each question |
| `docs/modules/ai/jarvis/jarvis_gold_set.html` | The page, rebuilt with those scores |

- It takes the newest answer of each question across **all** run folders. Don't run it on a half-finished run, or the page mixes old and new.
- `questions.rb dashboard` alone rebuilds the page but does not bring in new scores.

Check that the scores came from this run, and see what moved:

```bash
ruby -rjson -e 'b,a=ARGV[0,2].map{|f|JSON.parse(File.read(f))["questions"].to_h{|q|[q["id"],q]}}; ids=a.keys&b.keys
puts "from this run: #{a.values.count{|q|q["run"]==ARGV[2]}} of #{a.size}"
{"before"=>b,"after"=>a}.each{|n,s| q=s.values_at(*ids); j=q.select{|x|%w[yes no].include?(x["backed"])}
puts "#{n}: #{q.size} questions, average #{(q.sum{|x|x["score"]}/q.size.to_f).round(2)}, main point right #{q.count{|x|x["main_right"]}}, backed #{j.count{|x|x["backed"]=="yes"}} of #{j.size}, at 1: #{q.count{|x|x["score"]==1}}"}
puts "main point now wrong: #{ids.select{|i|b[i]["main_right"]&&!a[i]["main_right"]}.join(",")}"
puts "main point now right: #{ids.select{|i|!b[i]["main_right"]&&a[i]["main_right"]}.join(",")}"
puts "down by 2 or more: #{ids.select{|i|a[i]["score"]<=b[i]["score"]-2}.join(",")}"' tmp/jarvis_gold/$NAME/scores_before.json docs/modules/ai/jarvis/evaluation_runs/latest_scores.json $NAME
```

Then open the page and look: `xdg-open docs/modules/ai/jarvis/jarvis_gold_set.html`

**The scores to compare with** (972 questions, newest answer 28 December):

| Average | Main point right | Backed | At 1 |
|---|---|---|---|
| 4.38 | 952 of 972 (97.9%) | 807 of 834 that could be told | 7 |

Three things make this comparison rough. Say so in the report:

- The old scores come from many runs, and 39 were spot checks just after a fix, which flatter.
- Since 29 December the marker no longer marks down an opening line such as "Checking…". Averages rise a little from that alone.
- Sonnet varies from run to run. A few questions up or down is not a change.

G929, G937 and G990 have never been scored; this run gives them their first score.

## 4. Every answer, in a file

```bash
ruby $T/report.rb tmp/jarvis_gold/$NAME docs/modules/ai/jarvis/evaluation_runs/$NAME
```

It writes `NAME_answers.md` (to read) and `NAME_answers.jsonl` (to work with).

## 5. The findings, by hand

Read **every score of 1 and every wrong main point** before believing it: the answer, its lookups in `lookups.jsonl`, and the right answer. Some are faults of the marker or of the right answer.

Write `docs/modules/ai/jarvis/evaluation_runs/NAME.md`, with [2026-12-28_claude.md](evaluation_runs/2026-12-28_claude.md) as the model:

1. The result in one sentence, then the table of before and after.
2. Each area: questions, average, main point right, at 1. The end of `run.log` has it.
3. Each wrong main point: what was asked, what went wrong, why.
4. Causes, counted, and where each fix belongs:

| Cause | The fix goes in |
|---|---|
| lookup | The lookup's code |
| choice | The lookup's description, in `app/packs/ai/mcp_server/ontology/` |
| reading | The description, or the words the lookup returns |
| question | The right answer. The owner decides |
| data | The demo records |
| delivery | Jarvis's instructions |

5. What wasn't asked or marked, and the three cautions above.

**List the fixes; don't make them** unless the owner asked for that too.

## 6. Tell the owner

- Lead with the main point right, before and after, then the weakest areas and why. Short tables, simple words.
- Give the full path of the page, `docs/modules/ai/jarvis/jarvis_gold_set.html`.
- Say what is uncommitted: the scores file, the page, the two answer files and the findings. Ask before committing them.

More detail: `.claude/skills/jarvis-gold-set/SKILL.md` and section 7 of [the framework](jarvis_evaluation_framework.md).
