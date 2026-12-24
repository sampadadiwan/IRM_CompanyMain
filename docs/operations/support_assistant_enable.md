# Turn on the Support Assistant for an entity and its users

**There is no on/off switch for a single user.** You turn it on for the entity, and every fund-manager user in it
gets it. A user is only left out by their role.

## Key concepts

| Term | Meaning |
|---|---|
| Support Assistant | The in-app chat that answers "why" and "how" questions about the entity's own records |
| Customer Support Agent | The agent record behind the chat. Each entity needs its own, enabled, with chat on |
| MCP / AI Client Integration | The data access the assistant shares with external AI tools such as Claude or ChatGPT |
| "Login as" | CapHive support signed in as a client's user |

## What has to be on

```mermaid
flowchart TD
  A[Entity permissions:<br/>Enable Support Assistant + Enable Mcp] -->|on| B[Entity settings:<br/>Enable AI Client Integration]
  B -->|on| C[Allow access for:<br/>Fund Managers]
  C -->|ticked| D[Customer Support Agent:<br/>Enabled + Enable Chat Assistant]
  D -->|on| E[User: employee role,<br/>not acting as investor, not an RM]
  E -->|yes| F[Support Assistant shows]
  A -->|off| X[Nothing shows, no message]
  B -->|off| X
  C -->|not ticked| X
  D -->|off| X
  E -->|no| X
```

## Steps

### A. License the entity (CapHive admin)

1. Go to `/admin/entities`, open the entity, click **Edit**, then open the **Features** tab.
2. Under **Permissions**, tick **Enable Support Assistant** and **Enable Mcp**, then save.

### B. Allow the users (the entity's company admin, or CapHive support mapped to the entity)

3. Open the company menu, then **Company Profile**, then **Edit**.
4. Under **AI Client Integration (MCP)**, tick **Enable AI Client Integration**.
5. Under **Allow access for**, tick **Fund Managers**, then save.

> This also lets those users connect external AI tools. Leave **Allowed AI Clients** unticked to allow all of them, or
> tick only the ones the entity wants.

### C. Check the agent (same person, logged in to that entity)

6. Open the company menu, then **Agents** (`/support_agents`).
7. If **Customer Support Agent** is missing, click **Setup All Agents**. Read the list first: it creates every missing
   agent, not just this one.
8. Open **Customer Support Agent**, click **Edit**, and tick **Enabled** and **Enable Chat Assistant**.
9. Pick an **AI Model** whose provider has a key under **LLM Keys**. If the entity has no key, add one first, or the
   form can't be saved.

### D. Check the user

| Check | Needed |
|---|---|
| Belongs to | This entity, not a parent or group company |
| Role (**Users → Edit → Roles**) | Includes `employee`; `company_admin` alone is not enough |
| Acting as | Employee, not investor |
| RM role | Must not have it |
| Module access | Decides which records the assistant can look up |

## Test it

1. Have **the user log in themselves** and refresh the page.
2. Press **S**, or open the **+** menu and choose **Ask the Support Assistant**. Fund entities also show a
   **Need help?** bubble on the dashboard.
3. Ask "Why is this investor's uncalled commitment what it is?"
4. Expect an "Investigating…" line, then an answer.

## If it doesn't show

| Symptom | Likely cause | Fix |
|---|---|---|
| Nobody in the entity has it | A switch in A, B or C is off | Go through A to C again |
| One user doesn't have it | Their role or persona | Check D |
| Hidden when support uses "Login as" | Releases without the "Login as" change hide it from support | Test with the user's own login |
| The icon opens Jarvis instead | The entity's Jarvis front door setting is "jarvis" | A super admin changes it in the entity's **AI & Jarvis** tab |
| "You've reached today's limit…" | 50 questions per user per day by default | A super admin changes the limit in the **AI & Jarvis** tab |

## Turn it off

- Untick **Enable Support Assistant** (step 2). It takes effect from the next page load or question.
- Leave **Enable Mcp** on if the entity uses Jarvis or external AI tools.

## Where this is in the code

| What | Where |
|---|---|
| Who gets it | `SupportAgentPolicy#support_assistant?` |
| AI integration switches and roles | `McpGovernance` |
| Creating the agent | `SupportAgentsSetupService` |
| Full design | [support_assistant.md](../modules/ai/support_assistant.md) |
