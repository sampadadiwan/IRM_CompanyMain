# Customer Support Agent — User Guide

The Customer Support Agent is an AI-powered chatbot built into the CapHive platform. It helps Fund Manager (FM) users get instant answers to platform support questions — how to use features, troubleshoot issues, and understand their data — without waiting for the support team.

> **Where to find it:** Sidebar → [**Dashboard**](/entities/dashboard), then the **"Need help? Ask Customer Support Agent"** bubble in the bottom-right corner (fund entities). On any other fund-side page, press **S** or open the **+** menu and choose **Ask the Support Assistant**. It shows only once it is [switched on for your organisation](#how-it-is-switched-on). CapHive support staff review feedback and escalations from [**CS Reviews**](/cs_feedback_reviews) in the sidebar, which needs the support role.

When the agent cannot answer a question, it escalates the conversation to the CapHive support team, who review and respond through the CS Feedback Review Dashboard.

This guide is divided into two parts:

1. **For Fund Manager Users** — How to use the support chat to get help
2. **For the CapHive Support Team** — How to use the CS Feedback Review Dashboard to monitor quality, handle escalations, and take action

---

## Table of Contents

### Part 1: For Fund Manager Users
1. [Getting Started](#getting-started)
2. [Opening the Chat](#opening-the-chat)
3. [Asking Questions](#asking-questions)
4. [What the Agent Can Help With](#what-the-agent-can-help-with)
5. [Understanding Responses](#understanding-responses)
6. [Rating Responses](#rating-responses)
7. [Providing Feedback Notes](#providing-feedback-notes)
8. [When the Agent Escalates to a Human](#when-the-agent-escalates-to-a-human)
9. [Managing Chat Sessions](#managing-chat-sessions)
10. [Tips for Getting the Best Answers](#tips-for-getting-the-best-answers)
11. [Frequently Asked Questions (FM)](#frequently-asked-questions-fm)

### Part 2: For the CapHive Support Team
12. [Support Team Overview](#support-team-overview)
13. [Accessing the CS Feedback Review Dashboard](#accessing-the-cs-feedback-review-dashboard)
14. [Understanding the Dashboard Layout](#understanding-the-dashboard-layout)
15. [The Feedback Queue](#the-feedback-queue)
16. [The Escalation Queue](#the-escalation-queue)
17. [Using Filters](#using-filters)
18. [Reviewing a Feedback Item](#reviewing-a-feedback-item)
19. [Understanding Judge Scores](#understanding-judge-scores)
20. [Taking Actions on Feedback](#taking-actions-on-feedback)
21. [Re-testing a Question](#re-testing-a-question)
22. [Handling Escalations](#handling-escalations)
23. [Entity Scoping and Client Mappings](#entity-scoping-and-client-mappings)
24. [Frequently Asked Questions (Support Team)](#frequently-asked-questions-support-team)
25. [Related Guides](#related-guides)

---

# Part 1: For Fund Manager Users

---

## Getting Started

The Customer Support Agent is available once CapHive and your company admin have switched it on for your entity (organisation). You have nothing to install — look for the chat bubble in the bottom-right corner of your dashboard, or press **S** on any fund-side page.

### Who Can Use It

Once it is on, and **Fund Managers** are allowed under **AI Client Integration (MCP)**, every fund manager user with the **employee** role can use the chat:
- Company Admins
- Operations Managers
- Operations Users
- Any employee-level user

There is no switch for one person.

### How It Is Switched On

1. **CapHive** switches on the **Support Assistant** and **MCP** permissions for your organisation; ask CapHive support.
2. **Your company admin** opens **Company menu → Company Profile → Edit** and, under **AI Client Integration (MCP)**, ticks **Enable AI Client Integration** and **Fund Managers**. This also lets those users connect external AI tools.
3. **Your company admin** opens [**Company menu → Agents**](/support_agents). If **Customer Support Agent** is missing, **Setup All Agents** creates it, along with any other missing agents. On its **Edit** page, **Enabled** and **Enable Chat Assistant** must both be ticked.

It is then on for every fund manager user with the employee role; it cannot be switched on for one person only.

### What You Need

- A web browser logged into CapHive
- An active CapHive account within an entity that has the Customer Support Agent enabled

---

## Opening the Chat

When you navigate to your FM dashboard, you will see a floating chat bubble in the bottom-right corner of the screen:

- A label reads **"Need help? Ask Customer Support Agent"**
- Next to it is a round blue button with a chat icon

**To open the chat**, click anywhere on the bubble or the blue button. A chat window opens in the bottom-right corner. It looks and works like CapHive's other AI chats: your questions in grey bubbles on the right, answers as plain text with tables in bordered cards, and a rounded question box at the bottom.

**To close the chat**, click the **X** (Close) button in the window's header. The bubble is hidden while the window is open and reappears when you close it.

The chat window can also be:
- **Maximised** — Click the expand icon (Maximise) to fill the screen; your conversations then show in a list beside the chat. Click again to restore.
- **Dragged** — Click and hold the window's header (not its buttons) to drag it to a different position on screen.
- **Resized** — Drag the edges of the window to resize it.

---

## Asking Questions

Once the chat is open, you will see a welcome screen with a text input at the bottom.

### Quick-Start Suggestions

The welcome screen shows sample questions you can try:

- "Why is this investor's uncalled commitment what it is?"
- "Why didn't this capital call notice go out to everyone?"
- "How is the management fee worked out for this fund?"

Each suggestion has two parts: click its text to put it in the question box (so you can edit it first), or click **Ask** beside it to send it straight away.

### Typing Your Own Question

1. Click the question box at the bottom of the chat window
2. Type your question in plain English (**Shift+Enter** starts a new line)
3. Press **Enter** or click the round blue arrow button

When you open the chat from a record's page, a **This page: …** button above the question box shows which record your question is about. Leave it on to ask about that record, or click it to leave the page out.

Under the question box, **Model** shows which AI model answers. It normally starts on Gemini Helium. Your own choice applies from your next question; the list holds the models your company has a key for.

Your question appears straight away, with an "Investigating…" line under it while the agent works. A simple question is answered within seconds; one that needs your records looked up can take up to a minute. If the agent cannot be reached, the answer reads **Not answered** with the reason and your question is put back in the box so you can press **Enter** to try again.

---

## What the Agent Can Help With

The Customer Support Agent draws on three sources of information to answer your questions:

### 1. Platform User Guides
The agent has access to all CapHive user guides covering features such as:
- Capital calls, distributions, and commitments
- Investor onboarding and KYC
- Fund management and reporting
- Document management
- Dashboard widgets and customisation
- Notification preferences
- And many more

**Best for:** "How do I..." questions, step-by-step instructions, feature explanations.

### 2. Your Entity's Live Data
The agent can query your organisation's actual data in CapHive — investors, funds, capital calls, KYC records, and more. All queries are scoped to your entity only; the agent cannot see other organisations' data.

**Best for:** "Show me..." or "How many..." questions, data lookups, status checks.

### 3. Your Past Conversations
The agent can search your previous support conversations for context on recurring questions or follow-up queries.

**Best for:** Continuing a previous conversation topic, referencing something you asked before.

### What It Cannot Help With

- **General knowledge** unrelated to CapHive (e.g. investment advice, market data)
- **Actions that change data** — the agent is read-only; it cannot create, update, or delete records on your behalf
- **Other organisations' data** — the agent is strictly scoped to your entity
- **Highly technical or engineering-level questions** — for these, the agent will escalate to the support team

### When the Support Assistant is switched on: "why" questions

The **Support Assistant** is the same chat under its newer name. As well as "how do I" questions, it answers
**"why"** questions about your own records, such as *"Why didn't Ravi get the call notice?"* or *"Why is my
management fee this amount?"*. It works them out by looking at your organisation's data, as you, and at how
CapHive calculates things, and then explains the result in plain words.

- **Your question gets an "Investigating…" line** while it is worked on, with short steps under it such as
  "Looking up investors" or "Reading how the app works this out". You can leave the window open; the answer
  appears by itself.
- **The answer uses cards**: a **Summary**, then key figures, checks and **What to do** where they help.
- **Under each answer** a grey line reads *Based on app version … · data as of …*. Quote it if you report the
  answer to CapHive support; it tells them exactly which release and which moment the answer was based on.
- **It explains, it never shows code** or internal names, and it never shows passwords or keys.
- **Access questions get one fixed reply.** If the answer depends on something you may not see, it says:
  *"You don't have access to this, or it isn't available to you. Please contact support if you think you
  should."* It does not explain access rules.
- **Limits:** 50 questions per person per day, on the web and on WhatsApp together, unless CapHive has set
  another number for your organisation, and 2,000 characters per question.
- **It can fix a Word template for you.** Ask it to check a document template. If it finds problems it can fix
  itself, ask for the fix, read the warning, and reply "yes, overwrite". That is the only thing it can change.

Who has it: CapHive switches it on per organisation, and your company admin must also have **AI client
integration** on in Settings with your role allowed. Investor (LP) logins never get it, on the web or on
WhatsApp.

#### What the Support Assistant can look up

It can look up records only in the parts of CapHive that are switched on for your organisation **and** in your
own module access, the same switches that show those menus to you. If a part is off, it cannot look those
records up, and it says so and offers to pass your question to CapHive support.

| Area | What it can look up | Switched on by |
|---|---|---|
| Funds | Funds, capital calls, commitments, remittances, distributions, fund formulas, fee rates, call fees and the fee lines on a remittance, portfolio companies and valuations | Funds in your module access |
| Loans | A debt fund's loans, payments due, receipts, income, covenants, what needs attention, and the fund's own borrowing | Funds, plus the organisation's debt funds feature |
| Account entries | Account entries and how one was worked out | Funds, plus the organisation's Account entries feature |
| Units | Fund units | Funds, plus the organisation's Units feature |
| Deals | Deals, each investor's pipeline step and days idle, and a deal's steps | Deals in your module access |
| Open-ended funds | NAVs, subscription and redemption orders, dealing days and the fund's dealing terms (never its bank details) | Funds, plus the organisation's Open-ended funds feature |
| Fund ledger | Ledger journals, their lines and whether they balance | Funds, plus the organisation's Fund ledger feature |
| Financial statements | Statements and their integrity checks | Funds, plus the organisation's Account entries feature |
| Side letters | Side letters and the obligations owed under them | The organisation's side-letter agent |
| Investors, KYC, documents, approvals, imports, KPIs | Those records | The matching module in your module access |
| Workflows | Where a record's journey is | The organisation's workflow templates feature |
| Always available | Notifications sent, email bounces, change history, your tasks and notes, email templates | — |

Within an area it still sees only what you can see on screen: for example only the deals and funds you have
access to, and only the tasks assigned to you in the organisation you are working in.

---

## Understanding Responses

The agent formats responses using rich text:

- **Headers** for organising sections
- **Bold text** for emphasis on important terms and menu paths
- **Numbered steps** for step-by-step instructions
- **Bullet points** for lists
- **Tables** for structured data
- **Code blocks** for technical references

When the agent references a specific CapHive feature, it will typically include the navigation path (e.g. "Go to **Stakeholders → View Stakeholders**, open the stakeholder, then the **Users** tab") so you can follow along in the platform.

---

## Rating Responses

After every agent response, you will see two icons beneath the message:

- **Thumbs Up** (**Helpful**) — Click if the response was helpful and accurate
- **Thumbs Down** (**Not helpful**) — Click if the response was unhelpful, incorrect, or incomplete

### Why Rating Matters

Your ratings directly help improve the agent:
- **Positive ratings** confirm that the agent is answering correctly
- **Negative ratings** flag responses for review by the CapHive support team, who use them to improve guides and agent behaviour

Rating is optional but encouraged — it takes one click and makes a real difference.

---

## Providing Feedback Notes

When you click **Thumbs Down**, a text input appears below the message:

1. Type a brief note explaining what was wrong (e.g. "The steps are outdated" or "It didn't mention the new KYC tab")
2. Click **Send** to submit your note

Your feedback note is attached to the response and visible to the support team when they review flagged items. The more specific your note, the faster the team can improve the answer.

---

## When the Agent Escalates to a Human

Sometimes the agent determines it cannot fully answer your question. When this happens:

1. The agent tells you, in its own words, that it is handing your question to the CapHive support team
2. The chat session is marked as **escalated**
3. An email notification is sent to the CapHive support team with your question and conversation context
4. The escalation appears in the support team's review dashboard

### What Happens Next

- **You can continue chatting** in the same session — the agent will still answer your new questions.
- Each subsequent response will include a note at the top: *"Note: Your earlier query has been escalated to our support team and is being reviewed."* This reminds you that the escalated issue is still being handled by the support team.
- The support team will review your escalated question and may contact you directly. The platform does not email you automatically.
- Once the support team resolves or dismisses the escalation, the note will no longer appear.

You do **not** need to start a new conversation after an escalation — the agent remains available to help with other questions while the escalated issue is being reviewed separately.

### Reasons for Escalation

The agent may escalate for several reasons:
- **You requested it** — You asked to speak to a human
- **Low confidence** — The agent is not confident in its answer
- **Complex issue** — The question requires human judgment
- **Maximum attempts reached** — The agent tried multiple approaches but could not find a satisfactory answer

---

## Managing Chat Sessions

### Starting a New Conversation

Click the **New chat** button (pencil icon) in the chat window's header to start a fresh conversation. Your next question starts it; your previous conversation is saved and listed under **Conversations**.

### Viewing Past Sessions

Click the **Conversations** button in the chat window's header. The window shows your past conversations, newest first and grouped Today / Yesterday / Previous 7 days / Older, each with its first question and when it last changed; a search box filters them. Click one to open it — a question you then ask continues that conversation. A conversation handed to the CapHive support team shows an **Escalated** badge. When the window is maximised, the list stays beside the chat.

### Sharing, Downloading or Deleting a Conversation

With a conversation open, the window's header also has:

| Button | What it does |
|---|---|
| **Copy link to this conversation** | Copies a link to a read-only page of the conversation. A colleague can open it only if they are in your company, have the Support Assistant, and can open every record the conversation links to |
| **Download as PDF** | Saves the questions and answers as a PDF |
| **Delete this conversation** | Removes it from your list after you confirm. Its link and PDF stop working. This cannot be undone |

### Session Auto-Expire

If your latest conversation has been idle for more than 30 minutes, the window opens on a new conversation, and your next question starts it. The older conversation stays under **Conversations**; open it from there to continue it.

---

## Tips for Getting the Best Answers

1. **Be specific** — "How do I add a notification topic preference for an investor?" works better than "How do notifications work?"
2. **Ask one thing at a time** — The agent handles single, focused questions more effectively than multi-part queries
3. **Mention the feature name** — If you know the feature (e.g. "capital calls", "investor KYC"), include it in your question
4. **Ask follow-ups** — The agent remembers the current conversation, so you can ask "Can you show me the exact steps?" after an initial answer
5. **Use the suggestions** — The sample questions on the welcome screen are designed to showcase what the agent can do well

---

## Frequently Asked Questions (FM)

### Navigation and getting there

**Where do I find the Customer Support Agent?**
Open your dashboard from the sidebar ([**Dashboard**](/entities/dashboard)) and look for the floating bubble in the bottom-right corner that reads **"Need help? Ask Customer Support Agent"**. Click the bubble or its blue chat button to open the chat window. See [Opening the Chat](#opening-the-chat).

**I don't see the chat bubble on my dashboard. Why?**
The bubble only appears on the fund manager dashboard of a fund entity, and only once the assistant is switched on for your organisation. If your colleagues see it and you do not, check you are on [**Dashboard**](/entities/dashboard); if you are, your role is most likely not allowed, so ask your company admin. If your organisation uses Jarvis as its assistant, the assistant icon opens Jarvis and the bubble is not shown.

**Is the support chat available on other pages?**
Yes. The bubble is only on the dashboard, but on any fund-side page you can press **S**, or open the **+** menu and choose **Ask the Support Assistant**. Chat bubbles on stakeholder, portfolio or report pages are different assistants that answer questions about that data. For reading guides directly, use [**User Guides**](/user_guides) in the sidebar.

**Who in my organisation can use the support chat?**
Once it is switched on, every fund manager user with the **employee** role can use it, including company admins and operations staff who have that role. Investor (LP) logins see the investor dashboard instead, so they do not get this chat.

**How do I get back to a previous conversation?**
Open the chat window and click **Conversations** in its header. It lists your past conversations, newest first; click one to open it and keep asking in it. See [Viewing Past Sessions](#viewing-past-sessions).

**What is the difference between the Customer Support Agent and the Support Assistant?**
None: they are two names for the same chat. The bubble and the agent's card say **Customer Support Agent**, and the menus and newer screens say Support Assistant. It answers how-to questions from these guides and explains why your own records show what they show. The CapHive support team are people; the chat passes your question to them when it cannot help.

**How is it different from the Portfolio Assistant and the other chat bubbles?**
The Customer Support Agent helps you use CapHive and explains its figures, on every fund-side page. The [Portfolio Assistant](support_agents_user_guide#7-11-portfolio-assistant) answers questions about your portfolio companies, on their pages, and the LP Assistant answers investors about their own holdings. If you are not sure, ask the Customer Support Agent.

### Using the chat and managing conversations

**How do I ask the agent a question?**
Open the chat window, type your question in plain English in the box at the bottom and press **Enter**. On a new conversation you can also click a suggested question's text to fill it in, or its **Ask** button to send it at once. See [Asking Questions](#asking-questions).

**How do I start a fresh conversation?**
Click **New chat** (pencil icon) in the chat window's header. Your current conversation is saved and stays available under **Conversations**. See [Starting a New Conversation](#starting-a-new-conversation).

**How do I rate a response?**
Click the **Thumbs Up** or **Thumbs Down** icon under the agent's message. Rating is optional and takes one click. See [Rating Responses](#rating-responses).

**How do I tell the support team what was wrong with an answer?**
Click **Thumbs Down**, type a short note in the box that appears (for example "the steps are outdated") and click **Send**. The note is attached to that response for the support team. See [Providing Feedback Notes](#providing-feedback-notes).

**How do I ask to speak to a human?**
Tell the agent in the chat, for example "I want to talk to someone from support". The agent escalates the conversation with the reason **Customer Requested** and tells you it is handing the question to the support team. See [When the Agent Escalates to a Human](#when-the-agent-escalates-to-a-human).

**Can I make the chat panel bigger or move it?**
Yes. Click **Maximise** in the header for full screen, drag the header to move the window, or drag its edges to resize it. Click **Maximise** again to restore the normal size.

**Can I delete a conversation?**
Yes. Open it and click **Delete this conversation** (bin icon) in the window's header, then confirm. It leaves your list, and its link and PDF stop working. This cannot be undone, and it does not give back any of today's questions.

**How do I share a conversation with a colleague?**
Open the conversation and click **Copy link to this conversation** in the window's header, then send the link. Your colleague sees it read-only, and only if they are in your company, have the Support Assistant, and can open every record the conversation links to. For anyone else, use **Download as PDF** and check what it contains before you send it.

**How do I save a conversation as a PDF?**
Open the conversation and click **Download as PDF** in the window's header. The PDF holds your questions, the answers and the line that shows what each answer was based on.

**How do I choose which AI model answers?**
Use the **Model** list under the question box. It holds the models of the AI providers your company has a key for, and the choice applies from your next question. A conversation remembers the last model you used in it. If the list is short, a company admin can add keys under [**Agents → LLM Keys**](/support_agents/llm_keys).

**How do I ask about the record I am looking at?**
On the record's page press **S**. The button above the question box reads **This page: …** with the record's name, so you can ask "why is this amount so low?" without naming it. Click the button to switch it off for a general question.

**Can it check or fix a document template?**
Yes. Ask it to check the template by name, or open the template and ask about this page. It lists the merge fields that will not fill. If it can fix them, ask for the fix: it shows a warning, and changes the file only if your next message says "yes, overwrite", within 15 minutes. The old file is kept as a copy. You must be allowed to edit the template.

**How is the Customer Support Agent turned on for my organisation?**
CapHive switches on the permission for your organisation, then your company admin allows **Fund Managers** under **AI Client Integration (MCP)** and checks the agent under [**Company menu → Agents**](/support_agents). It is then on for every fund manager user with the employee role, not for one person only. See [How It Is Switched On](#how-it-is-switched-on).

### Why use the Customer Support Agent

**Why should I use the support chat instead of emailing support?**
It answers immediately, at any time, from the same user guides the support team uses, and usually includes the exact menu path to follow. If it cannot help, it hands your question to the support team with the conversation attached, so you do not have to explain it again.

**What kinds of questions can I ask?**
"How do I…" questions about any CapHive feature, "Why…" questions about a figure or a record ("why did this investor get no notice?"), "Show me / how many…" questions about your organisation's live data (investors, funds, capital calls, KYC and more), and follow-ups on things you asked before. See [What the Agent Can Help With](#what-the-agent-can-help-with).

**What can the agent not do?**
It cannot create, update or delete records (the one exception is fixing a Word template after you say "yes, overwrite"), give investment or market advice, or see other organisations' data. Engineering-level questions are escalated to the support team. See [What It Cannot Help With](#what-it-cannot-help-with).

### What happens when I…

**What happens when I send a question?**
The message joins your current session, or starts a new one if you have been idle for more than 30 minutes. The agent searches the guides and, when needed, runs read-only queries on your organisation's data, then replies; if enabled for your entity, the reply is also quality-scored in the background.

**What happens when I click Thumbs Down?**
A feedback record is created for that response and it appears in the support team's Feedback Queue for review, together with any note you add. Nobody is emailed; the support team works through the queue and uses it to fix guides or agent behaviour.

**What happens when I click Thumbs Up?**
Your positive rating is saved against the response. It does not go to the support team's queue unless the automatic quality score for that answer is low.

**What happens when the agent escalates my question?**
An escalation record is created, your session is marked as escalated, and an email with your question and recent messages goes to the CapHive support team members assigned to your organisation. You can keep chatting; each reply starts with a note that your earlier query is being reviewed.

**What happens when the support team resolves my escalation?**
Your session returns to normal and the "has been escalated" note stops appearing in replies. The platform does not email you automatically; the support team contacts you directly if your question needs an answer from them.

**What happens when I start a new conversation?**
The old session is saved under **Conversations** and the agent starts without its context. It can still search your past conversations when a question refers back to them.

### The Support Assistant ("why" questions)

**Why does my chat show "Investigating…" instead of answering at once?**
Each question is worked out in the background: the assistant looks up your records and how CapHive calculates them before answering. That takes longer than a guide lookup, usually under a minute. The steps under "Investigating…" show what it is doing; the answer replaces them by itself, so you do not need to refresh. See [When the Support Assistant is switched on](#when-the-support-assistant-is-switched-on-why-questions).

**Why did the assistant only say "You don't have access to this, or it isn't available to you"?**
The answer needed a record or a feature you may not see, or that is not available to your organisation. The assistant never explains access rules, so this one reply is all it gives. If you think you should have access, contact your company admin or CapHive support; they can check your role and the feature switches.

**What does "Based on app version … · data as of …" under an answer mean?**
It is the CapHive release the assistant read and the time it read your data. If you report an answer as wrong, include this line so the support team can see exactly what the assistant was looking at; a later release or later data can give a different answer.

**Can the Support Assistant change my data?**
No, with one exception: it can fix the merge fields in a Word template, and only after you reply "yes, overwrite" to its warning. Everything else is read-only and runs as you, so it sees what you can see on screen and nothing more. To change something else, follow the **What to do** steps in the answer yourself.

**What happens if I ask more than 50 questions in a day?**
The next question is not sent and the chat says *"You've reached today's limit of 50 questions. Please try again tomorrow or contact support."* The limit is per person and starts again the next day; CapHive can set a different number for your organisation. Questions asked on the web and on WhatsApp count towards the same 50, and deleting a conversation does not give questions back. On WhatsApp, a question over 2,000 characters gets *"Question is too long (2,000 characters at most)"*, and if CapHive switches the Support Assistant off for your organisation, your next WhatsApp question gets *"This assistant is no longer available."*, even in a conversation already under way.

**My answer says "The answer was interrupted. Please ask again." Why?**
The background work stopped before it finished, for example during a CapHive release. Nothing was changed; ask the question again.

**Why can't I see the Support Assistant when a colleague can?**
It needs three switches: CapHive's permission for your organisation, your admin's **AI client integration** setting, and your role being one of the allowed roles there. If your colleague has it and you do not, your role is most likely not allowed; ask your company admin. CapHive support staff always have it; when they are logged in as you, their conversations are kept apart from yours, and neither side sees the other's.

**A colleague cannot open the conversation link I sent. Why?**
The link works only for someone in your company who has the Support Assistant and can open every record the conversation links to. If one of those records is outside their access, the whole conversation is refused. It also stops working once you delete the conversation. Send them the PDF instead, if they may see what is in it.

**Why does the assistant say it can't look up deal records (or open-ended fund records) for me?**
That part of CapHive is switched off for your organisation, or it is not in your module access, so the assistant is not given those lookups at all. It cannot read the records and will not guess figures for them; it offers to pass the question to CapHive support instead. Ask your company admin to add the module to your access, or CapHive to switch the feature on for your organisation. The change applies from your next question. See [What the Support Assistant can look up](#what-the-support-assistant-can-look-up).

**Why can a colleague's assistant answer deal questions when mine can't?**
The lookups follow each person's own module access as well as the organisation's switches. If your colleague has Deals in their module access and you do not, their assistant gets the deal lookups and yours does not. Your company admin can change your module access.

**What happens to my open conversation when a feature is switched on?**
Nothing is lost. Earlier answers stay as they were; from your next question the assistant is given the lookups for the newly switched-on area.

**Does an external AI tool connected to CapHive (MCP) follow the same switches?**
Yes. An AI client connected with your login is offered exactly the lookups your Support Assistant would get, and a lookup for a switched-off area does not exist for it.

**Why doesn't the assistant show the bank details on an open-ended fund's terms?**
The fund's payment instructions are never returned to the assistant, so it cannot repeat them. Read them on the fund's open-ended settings screen.

### Troubleshooting and edge cases

**Is the agent available 24/7?**
Yes. The agent is always available as long as the CapHive platform is running. However, if the agent escalates to a human, the support team's response time depends on their working hours.

**Can the agent see my personal data?**
The agent can read your organisation's data in CapHive (investors, funds, capital calls and so on) to answer data questions, scoped to your entity as a whole. It cannot see other organisations' data or anything outside CapHive.

**What if the agent gives a wrong answer?**
Click **Thumbs Down** and leave a feedback note. This flags the response for review by the support team, who use it to correct the agent's knowledge.

**Can I use the agent on my phone?**
The chat bubble is part of the web dashboard, so use it from a browser. CapHive also has a WhatsApp channel for chat assistants, which only works where CapHive has set it up for your organisation; ask CapHive support whether it is available to you.

**Does the agent remember previous conversations?**
The agent remembers messages within the current session and can search your past sessions when relevant. It does not carry the full context of old sessions into a new one.

**Can I go back to a previous conversation?**
Yes. Click **Conversations** in the chat header to see and switch between past conversations.

**The escalation note keeps appearing in every reply. How do I stop it?**
The note shows until the support team resolves the escalation on their side. It belongs to that one session, so clicking **New chat** starts a conversation without it while the escalated question is still being handled.

**The agent described a menu or button I cannot see. What should I do?**
Some menus depend on your role or on features enabled for your organisation, so the item may be hidden for you. Click **Thumbs Down** and note what you see instead; the support team uses this to correct the guide.

**The agent started a new session on its own. Why?**
Sessions expire after 30 minutes without a message, so your next question opens a fresh session. The earlier conversation is still under **Conversations**. See [Session Auto-Expire](#session-auto-expire).

---

# Part 2: For the CapHive Support Team

---

## Support Team Overview

The CS Feedback Review Dashboard is the central hub for the CapHive support team to monitor and maintain the quality of the Customer Support Agent. It provides:

- **Feedback Queue** — Agent responses that received negative user ratings or low automated quality scores
- **Escalation Queue** — Conversations where the agent handed off to a human because it could not answer

The dashboard is designed to be a single queue for all support activity — both quality monitoring and human escalation handling happen in one place.

### Your Role

As a support team member, you use this dashboard to:

1. **Review flagged responses** — Understand why a response was flagged (user complaint or low quality score) and decide what action to take
2. **Handle escalations** — Read the conversation context when the agent escalated, and resolve the user's issue
3. **Re-test questions** — After improving guides or agent behaviour, replay the original question to verify the agent now gives a better answer
4. **Track patterns** — Spot recurring issues, missing guide content, or areas where the agent consistently struggles

---

## Accessing the CS Feedback Review Dashboard

1. Log in to CapHive with your **support team account**
2. In the left sidebar, click **CS Reviews**

Alternatively, open the [CS Feedback Review dashboard](/cs_feedback_reviews) from this link.

### Access Requirements

- You must have the **support** role in CapHive
- You will only see feedback and escalations for entities (clients) you are **mapped to** via Support Client Mapping (see [Entity Scoping and Client Mappings](#entity-scoping-and-client-mappings))

---

## Understanding the Dashboard Layout

The dashboard has three main sections:

### 1. Filters Bar (Top)

A row of dropdown filters that apply to both tabs:

| Filter | Options | Purpose |
|--------|---------|---------|
| **Entity** | All Entities, or select a specific client | Narrow results to one client |
| **Feedback Status** | All, Open, Needs Review, Resolved, Dismissed, Pending Engineering | Filter by review status |
| **Rating** | All, Positive, Negative | Filter by user's rating |
| **Judge Score ≤** | Enter a number (0–9) | Show only items scored at or below this threshold |
| **Escalation Status** | All, Open, Resolved, Dismissed | Filter escalations by status |

Click **Filter** to apply, or **Clear** to reset all filters.

### 2. Tab Navigation

Two tabs below the filters:

- **Feedback Queue (n)** — Shows the count of flagged agent responses
- **Escalation Queue (n)** — Shows the count of escalation records

Click a tab to switch views. The count in parentheses shows total items matching current filters.

### 3. Results Table

A table of items with columns specific to each tab (detailed below).

---

## The Feedback Queue

The Feedback Queue shows agent responses that need attention. An item appears here when:

- A user gave the response a **negative rating** (thumbs down), OR
- The automated **LLM judge scored the response below 5 out of 9**

High-quality responses with positive or no ratings do not clutter this queue — only items that need review appear.

### Feedback Queue Columns

| Column | Description |
|--------|-------------|
| **Entity** | The client organisation where this conversation happened |
| **User** | The FM user who asked the question |
| **Question** | The user's original question (truncated; hover to see full text) |
| **Rating** | User's rating: Negative (red badge), Positive (green badge), or dash (no rating) |
| **Judge Score** | Automated quality score out of 9. Scores of 4 or below are highlighted in red |
| **Status** | Current review status (Open, Needs Review, Resolved, Dismissed, Pending Engineering) |
| **Date** | When the feedback was created |
| **Action** | "View" button to open the detailed review page |

### Status Meanings

| Status | Meaning |
|--------|---------|
| **Open** | New item, not yet reviewed |
| **Needs Review** | Automatically flagged by the judge (low score) — requires human review |
| **Resolved** | Reviewed and action taken (e.g. guide updated, response validated) |
| **Dismissed** | Reviewed and determined to not need action (e.g. user error, irrelevant feedback) |
| **Pending Engineering** | Requires a platform change or bug fix — handed off to the engineering team |

---

## The Escalation Queue

The Escalation Queue shows conversations where the agent decided it could not answer and handed off to a human.

### Escalation Queue Columns

| Column | Description |
|--------|-------------|
| **Entity** | The client organisation |
| **User** | The FM user who was chatting |
| **Reason** | Why the agent escalated (see below) |
| **Summary** | The agent's summary of the issue (truncated; hover to see full text) |
| **Status** | Open (yellow), Resolved (green), or Dismissed (blue) |
| **Date** | When the escalation was created |
| **Action** | "View" button to open the escalation detail page |

### Escalation Reasons

| Reason | Description |
|--------|-------------|
| **Customer Requested** | The user explicitly asked to speak to a human |
| **Low Confidence** | The agent was not confident in the answer it could provide |
| **Complex Issue** | The question requires human judgment or is multi-faceted |
| **Max Iterations** | The agent tried its maximum number of tool calls (6) without reaching a satisfactory answer |

---

## Using Filters

Filters help you focus on what matters most. Some useful filter combinations:

### "Show me urgent items"
- Feedback Status: **Open** or **Needs Review**
- Rating: **Negative**
- This surfaces items where users explicitly flagged a problem and no one has reviewed yet

### "Show me low-quality responses for a specific client"
- Entity: (select client)
- Judge Score ≤: **4**
- This shows the worst-scoring responses for that client

### "Show me open escalations"
- Switch to the **Escalation Queue** tab
- Escalation Status: **Open**
- These are conversations waiting for human intervention

### "Show me everything that has been resolved"
- Feedback Status: **Resolved**
- Useful for auditing past decisions and seeing resolution notes

---

## Reviewing a Feedback Item

Click **"View"** on any row to open the detailed review page. This page has two columns:

### Left Column — Conversation Context

#### User Question Card
Shows the original question the FM user asked, along with the user's name, entity, and timestamp.

#### Agent Response Card
Shows the full response the agent gave. This is rendered with rich formatting (headers, bold, lists, tables) so you can read it as the user saw it.

#### Tool Calls Card
If the agent used tools to answer (searched guides, queried the database, or searched past messages), this card shows:
- Which tool was called
- What query or search terms were used
- How many results were returned
- Which guide files were searched

This helps you understand **how** the agent arrived at its answer — not just what it said.

#### Guide Files Searched Card
If the agent searched user guides, this card lists every guide file that was checked, along with a **Hit** (green) or **No Match** (yellow) badge indicating whether the guide contained relevant content.

A **No Match** badge is particularly useful — it may indicate a gap in the documentation that needs to be filled.

#### Re-test Card
See [Re-testing a Question](#re-testing-a-question) below.

### Right Column — Scores and Actions

#### Status Card
Shows the current status with a coloured badge, plus who reviewed it and any resolution notes.

#### User Feedback Card
Shows the user's rating (Positive, Negative, or No Rating) and any feedback notes they left.

#### Judge Scores Card
Shows the automated quality scores (see [Understanding Judge Scores](#understanding-judge-scores) below).

#### Linked Escalation Card
If this conversation was escalated, shows the escalation reason and summary with a yellow border.

#### Actions Card
The form for taking action on this item (see [Taking Actions on Feedback](#taking-actions-on-feedback) below).

---

## Understanding Judge Scores

When the judge is switched on for a client, every response from the Customer Support Agent is scored by an AI judge on three dimensions:

| Dimension | Score Range | What It Measures |
|-----------|------------|------------------|
| **Completeness** | 0–3 | Did the response fully answer the question? Were any steps or details missing? |
| **Grounding** | 0–3 | Was the response based on actual user guides or real data? Or did the agent make things up? |
| **Actionability** | 0–3 | Did the response tell the user exactly what to do? Were the steps clear and specific? |
| **Total** | 0–9 | Sum of the three scores |

### Score Interpretation

| Total Score | Interpretation | Action Needed |
|-------------|---------------|---------------|
| **7–9** | Good to excellent response | No action needed unless user flagged it |
| **5–6** | Acceptable but could be better | Review if time permits; consider guide improvements |
| **3–4** | Poor response | Review promptly; likely missing guide content or incorrect information |
| **0–2** | Very poor response | Review immediately; may indicate a systematic issue |

### Issues Flagged

The judge may also flag specific issues (shown as a bullet list under the scores). Common issues include:
- Missing steps in a procedure
- Information not grounded in any source
- Vague or generic advice instead of specific instructions
- Incorrect feature names or navigation paths

---

## Taking Actions on Feedback

At the bottom of the right column on the detail page, you will find the **Actions** card (only shown for items that are not yet resolved or dismissed).

### Steps to Take Action

1. **Read the conversation** — Understand the user's question and the agent's response
2. **Check the judge scores** — See where the response fell short
3. **Review the tool calls** — Understand what sources the agent used
4. **Write resolution notes** — This field is required. Describe what action you took or why you chose this status. For example:
   - "Updated the KYC guide section 3.2 with PAN resubmission steps"
   - "Response was correct — user misunderstood the navigation"
   - "Bug in capital call date picker — forwarded to engineering"
5. **Choose an action:**

| Action | When to Use |
|--------|-------------|
| **Resolve** | You have addressed the issue (updated a guide, confirmed the response was correct, contacted the user). Also resolves any open escalation on the same chat session |
| **Dismiss** | The flag is not actionable (user error, irrelevant feedback, duplicate) |
| **Pending Engineering** | The issue requires a code change, bug fix, or platform improvement — it cannot be fixed by updating guides |

A confirmation dialog will appear before each action is applied.

### Best Practices for Resolution Notes

- Be specific about what you changed: "Added section on notification preferences to the investor_access_tutorial.md guide"
- If dismissing, explain why: "User asked about a third-party integration not related to CapHive"
- If marking as pending engineering, describe the expected fix: "Agent is returning stale data for capital call amounts — needs cache invalidation fix"

---

## Re-testing a Question

After you have improved a guide or made changes that should improve the agent's answer, you can **replay the original question** through the agent to verify the improvement.

### How to Re-test

1. Open the detail page for a feedback item
2. Scroll down to the **Re-test** card (below the tool calls section in the left column)
3. Click **"Re-test this question"**
4. A confirmation dialog appears: "This will run the question through the agent again. Proceed?"
5. Click **OK**

### What Happens

- The agent receives the exact same question in a **new session**
- It processes the question using its current knowledge (including any guide updates you made)
- The new response appears directly on the page, below the Re-test heading
- You can compare the new response side-by-side with the original response above

### When to Re-test

- After updating a user guide that was missing information
- After correcting a guide that had outdated steps
- After verifying that a data issue has been fixed
- Before resolving a feedback item, to confirm the improvement

### Important Notes

- Re-testing creates a new chat session under your support account — it does not affect the original user's session
- The re-test uses the **current state** of the guides and data, so it reflects any changes you have made since the original response
- If the re-test still produces a poor answer, you may need to make further guide improvements before resolving the item

---

## Handling Escalations

When the agent escalates a conversation, the FM user can **continue chatting** in the same session. The agent keeps answering new questions, but each response includes a note reminding the user that their escalated query is being reviewed by the support team.

### Escalation Detail Page

Clicking **"View"** on an escalation row opens a dedicated escalation detail page (not the feedback review page). This page shows:

**Left column — Conversation at escalation point:**
- The last 2 messages (the user's escalation-triggering question and the agent's response) at the time the escalation was created

**Right column — Escalation details:**
- Entity name, user name and email
- Escalation reason (Customer Requested, Low Confidence, Complex Issue, or Max Iterations)
- Summary of the issue (written by the agent)
- Current status (Open, Resolved, or Dismissed)
- Resolve and Dismiss action buttons (shown only for open escalations)

### Escalation Workflow

1. **Escalation appears** in the Escalation Queue with status "Open"
2. **Review the context** — Click "View" to open the escalation detail page and see the conversation at the point of escalation
3. **Take action** — This may involve:
   - Reaching out to the user via email to answer their question directly
   - Updating a guide so the agent can handle similar questions in future
   - Investigating a platform issue if the question revealed a bug
4. **Resolve the escalation** — On the detail page, click "Resolve". A confirmation dialog will appear.
5. **Session updated** — The session status changes back to "active" and the escalation notice no longer appears in the user's responses

### If the Escalation is Not Actionable

If the escalation was triggered inappropriately (e.g. the user was testing the system, or the question was outside the platform's scope), you can **Dismiss** it on the escalation detail page. A confirmation dialog will appear before the action is applied. Dismissing does not reset the chat session: it stays marked as escalated and the user keeps seeing the escalation note, so use **Resolve** if the note should stop.

---

## Entity Scoping and Client Mappings

The dashboard respects your **Support Client Mapping** — you will only see feedback and escalations for the entities (clients) you are assigned to.

### How It Works

- Each support team member is mapped to one or more client entities via Support Client Mapping
- The Entity dropdown in the filters only shows your mapped entities
- All feedback and escalation data is scoped to those entities

### If You Cannot See Expected Data

- Verify your Support Client Mapping is **enabled** (check with your admin under Support Mapping in the sidebar)
- Verify the mapping has not expired (mappings have an end date)
- Verify the entity has a Customer Support Agent configured and enabled

---

## Frequently Asked Questions (Support Team)

### Navigation and getting there

**How do I open the CS Feedback Review Dashboard?**
Log in with your support account and click [**CS Reviews**](/cs_feedback_reviews) in the left sidebar. The **Feedback Queue** tab opens first; switch to **Escalation Queue** for escalations. See [Accessing the CS Feedback Review Dashboard](#accessing-the-cs-feedback-review-dashboard).

**I don't see CS Reviews in my sidebar. Why?**
The link is only shown to users with the CapHive **support** role, and the dashboard refuses everyone else. Ask a CapHive super-admin to give your account the support role.

**How do I open a single feedback item or escalation?**
Click **View** on its row. Feedback items open their review page and escalations open their own detail page. See [Reviewing a Feedback Item](#reviewing-a-feedback-item) and [Escalation Detail Page](#escalation-detail-page).

**Where are Support Client Mappings managed?**
Super-admins manage them from [**Support Mapping**](/support_client_mappings) in the sidebar. A mapping must be enabled and not past its end date for you to see that client's items. See [Entity Scoping and Client Mappings](#entity-scoping-and-client-mappings).

**Where do I turn the automatic judge on or off for a client?**
Open the client's **Customer Support Agent** from Company menu → [**Agents**](/support_agents), click **Edit**, and use the **Response Quality Judge** section: tick **Enable LLM-as-Judge** and choose a **Judge Model**, or leave it blank for the default. It runs only when the box is ticked.

### Working the queues

**How do I resolve, dismiss or park a feedback item?**
Open the item, type your **Notes (required)** in the **Actions** card and click **Resolve**, **Dismiss** or **Pending Engineering**, then confirm. See [Taking Actions on Feedback](#taking-actions-on-feedback).

**How do I resolve or dismiss an escalation?**
Open the escalation with **View** on the **Escalation Queue** tab and click **Resolve** or **Dismiss**, then confirm. Both buttons only show while the escalation is **Open**. See [Escalation Workflow](#escalation-workflow).

**How do I re-test a question after fixing a guide?**
Open the feedback item, scroll to the **Re-test** card and click **Re-test this question**, then confirm. See [Re-testing a Question](#re-testing-a-question).

**How do I focus on one client or on urgent items?**
Use the filters bar: pick the client in **Entity**, set **Feedback Status**, **Rating**, **Judge Score ≤** or **Escalation Status**, and click **Filter**. See [Using Filters](#using-filters) for ready-made combinations.

**Can I reopen a feedback item I resolved or dismissed by mistake?**
Not from the dashboard. The **Actions** card is hidden once an item is **Resolved** or **Dismissed**, while **Pending Engineering** items keep it so they can be resolved later. Ask engineering if a status really has to be reverted.

### Why the review workflow matters

**Why should the support team work these queues?**
Negative ratings and low judge scores are the main signal that a guide is missing, outdated or unclear. Working the queue fixes the source so the agent answers the next client correctly, instead of the same question failing again.

**Why re-test before resolving?**
It proves the guide change actually fixed the answer, using the current guides and data. If the re-test still gives a poor answer, keep the item open and improve the guide further.

### What happens when I…

**What happens when an escalation is created?**
A record appears in the **Escalation Queue** as **Open**, the user's session is marked escalated, and an email titled "[CS Escalation] <client> — <reason>" with the last 10 messages goes to support users with an enabled mapping to that client. If no one is mapped, it goes to the CapHive support mailbox.

**What happens when I resolve a feedback item?**
The item is marked **Resolved** with your name and notes, and any open escalation on the same chat session is resolved too, which clears the escalation note for the user. The user is not notified, and the item cannot be reopened from the dashboard.

**What happens when I dismiss a feedback item or mark it Pending Engineering?**
Only the item's status, your name and your notes change; no ticket is created and no one is notified. A linked escalation stays open, so handle it separately.

**What happens when I resolve an escalation?**
The linked chat session changes from "escalated" back to "active", and the escalation note no longer appears in the user's responses. Your name and the resolution time are recorded for audit; the user is not emailed.

**What happens when I dismiss an escalation?**
The escalation is marked **Dismissed** and leaves the open list, but the user's session stays marked as escalated, so their replies in that session keep showing the escalation note. Use **Resolve** if the user should stop seeing it.

**What happens when I re-test a question?**
The original question is run through the agent again under your support account, and the new answer appears on the page for comparison. The item's status does not change and the original user's session is untouched.

### Troubleshooting and edge cases

**How quickly should I respond to escalations?**
Although the user can keep chatting with the agent, the escalated issue stays unresolved until you act on it. Aim to review open escalations within the same business day.

**Can I see conversations from entities I am not mapped to?**
No. The dashboard is strictly scoped to your enabled mappings. If you need another entity's data, ask your admin to update your Support Client Mapping.

**How does the automated judge work?**
When the judge is enabled for the entity, every agent response is scored in the background by a separate AI model on completeness, grounding and actionability (0–3 each, 9 total). Responses scoring below 5 are marked **Needs Review** and appear in the Feedback Queue. See [Understanding Judge Scores](#understanding-judge-scores).

**Can I change the judge scoring threshold?**
No, the below-5 threshold is fixed at the platform level. What you can change per entity is whether the judge runs and which model it uses, on the Customer Support Agent's **Edit** page.

**What should I do if I see the same question failing repeatedly?**
This usually means a gap in the user guides. Check which guide files the agent searched on the detail page and whether they contain the answer; if not, update the guide and use **Re-test** to confirm the fix.

**Can FM users see the judge scores or my resolution notes?**
No. Judge scores, resolution notes and the review dashboard are only visible to support team members. FM users only see their own chat conversations and the thumbs up/down controls.

**Does the re-test affect the original user's experience?**
No. The re-test runs under your support account, not the user's, so the original conversation and session are untouched.

**What is "Pending Engineering" status for?**
Use it when the issue cannot be fixed by updating guides alone and needs a code change, bug fix or new feature. It keeps the item visible so support-driven engineering issues can be tracked and resolved later.

**Why is an item with a positive rating in the Feedback Queue?**
Items enter the queue on a negative rating or a judge score below 5. A thumbs-up answer that the judge scored low still needs a human check.

**Re-test says "Could not find the original user question". What now?**
The re-test needs the user's question that came before the flagged response in the same session, and it could not be found. Review the item from its conversation context and resolve it without a re-test.

---

## Related Guides

- [Support Agents](support_agents_user_guide) — how agents, including this one, are set up, edited and enabled per entity.
- [AI Features](ai_features_user_guide) — overview of the other AI tools in CapHive, including the Support Bot.
- [LLM Configuration Guide](llm_configuration_guide) — provider keys and default model used by chat assistants.
- [Investor Access Tutorial](investor_access_tutorial) — a frequent support topic the agent answers from the guides.
