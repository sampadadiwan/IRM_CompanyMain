# Brief for the subagent that drafts questions

Fill in the parts in `<…>`, then give the whole text to one general-purpose subagent. It drafts; it never saves.

---

Draft gold-set questions for the area `<key>`: <what the area covers>. Jarvis is the voice and typed assistant for fund staff in
CapHive (this repo). A gold question is one a CFO, operations person, fund manager, investment officer or analyst would really
ask, with the right answer worked out from a demo firm's records.

**Read only.** Change no repo file, commit nothing, run no Cucumber or `bin/pcuc`, call no live model, start no agents, never open
the MySQL server on port 33066. Write only in `<scratch folder>`. Read records with small `bin/rails runner` scripts on the local
database, each starting with `ActiveRecord::Base.connection.execute("SET SESSION TRANSACTION READ ONLY")` and taking under a minute.
If a table is missing, say so: never migrate.

**Read first**
1. `docs/modules/ai/jarvis/jarvis_evaluation_framework.md`, sections 3 to 5
2. The area's questions already in the set: `ruby .claude/skills/jarvis-gold-set/tools/questions.rb list <key>`, and a search of
   `config/jarvis/gold/items` for the same subject in other areas. Repeat none of them
3. The code, screens and user guide of the area: `<paths>`
4. Its lookups: `app/packs/ai/mcp_server/ontology/<files>`, with their tool classes. `caveats` and `unavailable` are the best
   source of traps

**Write <n> questions**
- As people speak: short, some vague, some with "that" or "it". <3 or 4> follow-up chains
- A spread of personas and kinds. At most 3 of the "do it for me" sort
- At least 3 in 10 from the person's work, whether or not a lookup can answer
- Traps: data not recorded, a name that fits two records, a wrong claim in the question, an old figure given as today's

**Answers**
- True of the records of "Demo Capital 1" (entity 2061) or "Banyan Ridge Capital" (entity 2108). Never invent a record: put a
  question that needs one in a separate list, with the record it needs
- Worked out from the tables, never from the lookup's own output, and checked a second way
- "Called" is approved calls only. Undrawn is committed less that
- 2 to 4 short facts, each with a figure, name or date. Dates in words. Two investor names at most in one fact
- `must_not`: likely wrong answers, said as the mistake ("the September balance given as today's"). Never a bare word or figure
  that a right answer could hold
- No email, phone, PAN, bank detail, sign-in date or real client's name. No em dashes. They/them for people

**`type` is the way Jarvis's router sends the question, not how hard it is:** C when it asks why or to explain, B when it asks how to
do something, otherwise A. See `app/packs/ai/jarvis/config/jarvis_router.yml`.

**Give back** `questions.json`: an array of objects with `area, persona, kind, question, type, facts, must_not, rationale, firm`, and
where needed `follows` (the exact words of the earlier question), `login` (someone other than the persona's own login), `truth`.
And `needs_records.json`, the same with `needs`.

**Report**, at most 700 words: the questions as a table with short answers; what cannot be answered today, ranked; exact old and new
wording for the ontology files; anything in the code that looked wrong, with file, line and evidence.
