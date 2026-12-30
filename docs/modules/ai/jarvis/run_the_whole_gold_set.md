# Run the whole gold set: a note for whoever runs it next

**No funds on this computer?** Start at [Build the funds](#build-the-funds).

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

**The firms are not in git, so a new computer has no funds to run on.** Check what you have:

```bash
bin/rails runner 'puts "FIRMS #{Entity.where(name: ["Demo Capital 1", "Banyan Ridge Capital"]).pluck(:name).sort.join(", ")}"' 2>/dev/null | grep '^FIRMS'
```

| You have | Do |
|---|---|
| Both firms, on the computer the answers were worked out on | Go to step 1 |
| Neither, and you want a result you can trust | [Build the three test firms](#build-the-three-test-firms-works-on-any-computer): 60 questions in each, with right answers worked out from what you built |
| Neither, and you need all 975 questions | [Build the two gold set firms](#build-the-two-gold-set-firms-close-not-exact), and read what won't match |

## Build the funds

One task builds a whole firm: investors, two closed-ended funds, a debt fund, an open-ended fund, companies with KPIs, deals and compliance. It plays the story through the app's own services.

- **Needs:** Redis, Elasticsearch, the XIRR service on port 8000, the file store, and a Gemini key in the Rails credentials. The key is only saved on the firm; the build asks Gemini nothing.
- **Never** on production or on the copy of production data (port 33066). The task refuses both. No email or message is sent.
- Several minutes a firm. Run it in the background, **one firm at a time**.
- `EXECUTE=0` prints the plan and creates nothing. `EXECUTE=1` builds.
- It ends with its own checks. **If one fails, or it stops halfway, don't use that firm.** The message names it: delete it from `/admin/entities` and build again. A name already in use is refused.

### Build the three test firms (works on any computer)

Same names, different figures. Firm 3 is **sealed**: report its scores by area, and never read its answers or failures.

```bash
bin/rails irm:seed_demo_entity SETUP=simple  ENTITY_NAME="Larkspur Capital" EXECUTE=1
bin/rails irm:seed_demo_entity SETUP=complex ENTITY_NAME="Tamarisk Capital" EXECUTE=1
bin/rails irm:seed_demo_entity SETUP=messy   ENTITY_NAME="Oleander Capital" EXECUTE=1
```

Keep these names: the question file uses them. Then work out the right answers from your own records, and write the questions. The files are always called 2125, 2126 and 2127, whatever ids your firms got:

```bash
T=.claude/skills/jarvis-gold-set/tools
W=tmp/jarvis_gold/three/new
DAY=$(date +%F)
mkdir -p $W
id() { bin/rails runner "puts \"ID #{Entity.find_by!(name: '$1').id}\"" 2>/dev/null | sed -n 's/^ID //p'; }
FIRM=$(id "Larkspur Capital") JSON_TO=$W/truth_2125.json bin/rails runner $T/three_firms_truth.rb
FIRM=$(id "Tamarisk Capital") JSON_TO=$W/truth_2126.json bin/rails runner $T/three_firms_truth.rb
FIRM=$(id "Oleander Capital") JSON_TO=$W/truth_2127.json bin/rails runner $T/three_firms_truth.rb
ruby $T/three_firms_questions.rb $W
```

It must say 60 questions three times. It stops and names the question if an answer could not be worked out. Now ask and mark, one firm after another, on **the same day** as the answers:

```bash
for one in "2125:Larkspur Capital" "2126:Tamarisk Capital" "2127:Oleander Capital"; do
  n=${one%%:*}; mkdir -p $W/run_$n
  EXTRA=$W/questions_$n.yml FIRMS="${one#*:}" AS_OF=$DAY ruby $T/ask.rb $W/run_$n extra > $W/run_$n/run.log 2>&1
  echo "== ${one#*:}"; grep -aE '^(STOPPED|asked|scores|main point|backed)|asked  average' $W/run_$n/run.log
done
```

- To go on after a stop, set `DAY` to the day the answers were worked out and run the loop again.
- **Compare with** 29 December: 97.2% main point right (firm 1 60 of 60, firm 2 58, firm 3 57).
- These scores do **not** go into the gold set page: skip `scores.rb`. Skip `three_firms_page.rb` too, as it would replace the saved results with your firms' answers.

### Build the two gold set firms (close, not exact)

```bash
bin/rails irm:seed_demo_entity ENTITY_NAME="Demo Capital 1" DEBT_FUND=0 SPV=0 EXECUTE=1
bin/rails irm:seed_demo_entity ENTITY_NAME="Banyan Ridge Capital" SPV=0 EXECUTE=1
```

The right answers were typed from the first two firms, built on 21 and 27 December 2026. The builder counts its dates back from the day you run it.

| Part | Will it match? |
|---|---|
| Commitments, money collected, holdings, returns up to 30 September 2026 | **Yes, if built by 31 December 2026.** The two firms were built six days apart, and these came out the same |
| Anything counted from the build day: Fund I's Calls 5 and 6, days late, tasks, notes, deal steps | No, it moves by days |
| Demo Capital 1's deals, what-if scenarios, account entries and fund rules | No. It was built by an older version, with one deal and 29 rules; the builder now makes more |
| One note added to Demo Capital 1 by hand on 27 December | Missing |
| **Anything, if built from 1 January 2027** | **No.** A new quarter has finished, so the whole story moves on by three months |

So on newly built firms:

1. Run step 1. "Figures gone stale" lists some differences, but only 23 questions can be checked that way.
2. Treat a wrong main point as a question for the records first, not as Jarvis's mistake.
3. **Don't run `scores.rb` and don't commit scores.** They would mix with those of the first two firms on the page.

For scores that belong on the page, run on the computer that has the first two firms.

## 1. Check first

`check.rb` compares some of the figures with your records. It **skips a firm you don't have without saying so**.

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
