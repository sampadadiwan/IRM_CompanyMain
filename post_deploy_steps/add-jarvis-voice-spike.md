# Post-deploy steps — add-jarvis-voice-spike

Jarvis (voice questions on the dashboard) ships switched off for every firm. These steps turn it on for the made-up
Demo Capital firm on staging only, so product can run the 30-question spike. Design:
`openspec/changes/add-jarvis-voice-spike/design.md`.

## staging_in

### jarvis-model-env — Set the Gemini Live model name
Set `JARVIS_LIVE_MODEL=<model>` (the Gemini Live model product chose) in the staging env file, then restart Puma and
Sidekiq. The model name is not hard-coded. Done when the variable is set and both are restarted (a restart is also what
makes the new `app/packs/ai/jarvis` folder load).

### jarvis-seed-demo — Create the Demo Capital firm
```
bundle exec rake jarvis:seed_demo
```
Prints "Demo Capital ready". On the first run it also prints, once, a random password for the demo users Meera and
Arjun: copy it to the person running the spike, it is stored nowhere else. A second run changes nothing and leaves
passwords alone.

### jarvis-enable-demo — Switch Jarvis on for Demo Capital
Admin › Entities › Demo Capital › Permissions: tick Jarvis. Then Admin › Entity settings › Demo Capital: add the firm's
Gemini key, MCP on, allowed roles. Done when Meera sees the Jarvis panel on the dashboard.

### jarvis-score — Score the 30-question run
After product has asked the 30 questions by voice:
```
bundle exec rake jarvis:score SESSION_IDS=1,2,3
```
Use the real session ids of the run. Share the score table with product and record go / adjust / stop in the change's
design.md.

### jarvis-qa-checklist — Run the QA checklist
Run `openspec/changes/add-jarvis-voice-spike/qa-checklist.md` on the staging build and record the sign-off.

## production

### jarvis-prod-off — Confirm Jarvis is off
Nothing to switch on. Confirm no firm has the Jarvis permission ticked (Admin › Entities). The spike is staging only;
set a firm's Jarvis allowances in Admin › Entity settings only if CapHive sells a higher allowance.
