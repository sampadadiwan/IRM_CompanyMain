# Granola Meeting Notes User Guide

CapHive reads your investor meetings from Granola and files each summary as a note on the right investor, so nobody has to copy meeting notes by hand.

> **Where to find it:** Sidebar → [**Stakeholders → Granola Meetings**](/integrations/granola/meetings) lists the meetings read. It appears once there is a Granola connection you may see. A company admin connects the firm's Granola from the Company menu (the house icon at the top right) → [**Integrations**](/integration_connections). To connect your own, use the **Granola** card on **My profile**.

## Contents

1. [How it works](#how-it-works)
2. [Before you start](#before-you-start)
3. [Connecting the firm's Granola](#connecting-the-firms-granola)
4. [Connecting your own Granola](#connecting-your-own-granola)
5. [How a meeting finds its investor](#how-a-meeting-finds-its-investor)
6. [What the note contains](#what-the-note-contains)
7. [The Granola Meetings page](#the-granola-meetings-page)
8. [When something changes later](#when-something-changes-later)
9. [Pause, reconnect and disconnect](#pause-reconnect-and-disconnect)
10. [Trying it with a simulated connection](#trying-it-with-a-simulated-connection)
11. [Frequently Asked Questions](#frequently-asked-questions)
12. [Related Guides](#related-guides)

---

## How it works

```mermaid
flowchart LR
    A["Meeting summary<br/>in Granola"] --> B["CapHive reads it<br/>about every 15 minutes"]
    B --> C{"Whose emails<br/>were on it?"}
    C -->|One investor| D["Filed<br/>note on the investor"]
    C -->|Not certain| E["To review<br/>a person chooses"]
    C -->|Nobody known| F["Ignored<br/>no note"]
    E --> D
    E --> G["Discarded"]
```

- **One way:** CapHive only reads from Granola. It never changes anything there.
- **Investors only:** notes are filed on investors (stakeholders), not on deals, funds or portfolio companies.
- **Certain or not at all:** CapHive files a meeting by itself only when it points to exactly one investor. Otherwise a person decides.

## Before you start

| You need | Why |
|---|---|
| **Integrations** and **Granola** switched on for your firm by CapHive support | Until then the Granola card says **Not enabled for your firm**. A company admin can click **Ask to enable** |
| A Granola **Business** or **Enterprise** plan | Granola only gives API keys on these plans |
| Your investors' people added as contacts (Stakeholder Users) and **approved** | Meetings are matched on their email addresses |

There are two kinds of connection. A firm can use either or both:

| | Workspace key | Your own key |
|---|---|---|
| Who connects it | A company admin | Anyone who works at the firm |
| Where | [**Integrations**](/integration_connections) | **My profile** |
| Meetings read | Those shared with the Granola workspace | Yours |
| Your private notes | Not included | Included in the note |
| Who sees its meetings | Company admins | You and company admins |
| Who gets its alerts | Company admins | You |

## Connecting the firm's Granola

1. In Granola, as a workspace admin, open **Connect › Workspace API keys** and create a key.
2. In CapHive, open [**Integrations**](/integration_connections), find **Granola** and click **Connect**.
3. Paste the key into **Workspace API key** and click **Connect**.

CapHive checks the key with Granola first. If Granola refuses it, nothing is saved. The key is stored encrypted, and only its last 4 characters are shown again. The first sync starts at once and reads the meetings of the last 90 days. A firm has one workspace connection at a time.

## Connecting your own Granola

1. In Granola, open **Connect › API keys** and create a key.
2. In CapHive, open **My profile**, find the **Granola** card and click **Connect**.
3. Read **What colleagues can see**, paste the key into **Personal API key** and click **Connect**.

> **What colleagues can see:** a filed note includes your private notes, and everyone who can see that investor's notes can read them. Company admins also see the title, date and attendees of every meeting read, including those not filed.

Company admins can sync, pause or disconnect your connection, but only you can put a new key in it.

## How a meeting finds its investor

CapHive looks only at the **email addresses of the attendees**. It never guesses from the title or the summary. Your own team's addresses are left out first, then:

| Who else was on the meeting | Where it goes |
|---|---|
| An approved contact of one investor, or that investor's primary email | **Filed** on that investor |
| People from two or more investors | **To review**, with up to 5 of those investors suggested |
| No known address, but one on the email domain of an investor's primary email | **To review**, with that investor suggested |
| Someone from an investor the note's author can't add notes to | **To review** |
| Nobody your firm knows, only a public address such as gmail.com, or only your own team | **Ignored** |

**Example.** Raj works at your firm. Jane is an approved contact of Acme Pension, Mark of Acme Co-invest, and Bluewater's primary email is `info@bluewater.co`.

| Raj meets | Result |
|---|---|
| `jane@acmepension.com` | A note on Acme Pension |
| Jane and Mark | Waits under **To review**. Tick one investor or both; each gets its own note |
| `tom@bluewater.co`, who isn't a contact | Waits under **To review**, with Bluewater suggested |
| Jane and Tom | A note on Acme Pension only. Once somebody is known exactly, email domains aren't looked at |
| `sam@startup.io`, unknown | **Ignored** |

## What the note contains

- The meeting's title and Granola's summary.
- Your private notes, under **Private notes**, when the meeting was read with your own key.
- The meeting's date, the investor's contact who attended, and a link to the meeting in Granola.
- The tag `granola`.

The note's author is the meeting's owner in Granola. When the owner has no login at your firm, it is the person who connected Granola. The investor's last interaction date moves to the meeting's date when that is later.

## The Granola Meetings page

Open [**Stakeholders → Granola Meetings**](/integrations/granola/meetings), or the **Meetings** tab of a Granola connection. Search by title, and use the four tabs:

| Tab | What is in it | What you can do |
|---|---|---|
| **To review** | Meetings CapHive wasn't certain about, with the reason under **Why it is here** | **File** the ticked suggestions, **Choose…** other investors, or **Discard** |
| **Filed** | Meetings with a note. **Filed by** names the person, or says "CapHive, by itself" | Click the investor to open the note |
| **Ignored** | Meetings with nobody your firm knows. No note is made and the summary isn't kept | **Re-match** one, or **Re-match all** |
| **Discarded** | Meetings someone chose not to file | Nothing: they stay discarded |

**Why it is here** says one of these:

| Reason | What to do |
|---|---|
| More than one investor is on it | Tick the right ones and click **File** |
| Only the email domain matches | Check that the suggestion is right, then **File** or **Choose…** |
| The meeting's owner can't open this investor | Someone with access to the investor files it |
| Nobody on your team to file it as | File it yourself; you become the author |
| It matches one investor now. Check it and file it | Click **File** |
| It no longer matches an investor | Click **Choose…** or **Discard** |

**Choose…** lists only the investors you have access to. Filing emails no one.

## When something changes later

| What changes | What happens to the note |
|---|---|
| The summary changes in Granola | The note is updated at the next sync |
| Someone edits the note's text or date in CapHive | The note stays as edited. Granola no longer updates it |
| Someone deletes the note in CapHive | It isn't created again |
| The meeting is deleted in Granola | The note stays |

## Pause, reconnect and disconnect

Open the connection from [**Integrations**](/integration_connections), or with **Open connection** on your profile's **Granola** card.

- **Sync now** reads at once instead of waiting for the next sync.
- **Actions → Pause** stops reading. After **Resume**, the meetings changed meanwhile are read.
- **Reconnect** is needed when Granola refuses the key: the connection shows **Needs reconnecting** with Granola's reason. Paste a new key and reading carries on from where it stopped.
- **Disconnect** erases the key in CapHive. The notes and the **Activity** history stay. Revoke the key in Granola yourself; CapHive can't do that for you.

Every connect, reconnect and disconnect is recorded in [Security Events](/security_events).

## Trying it with a simulated connection

A company admin can try Granola without a key, even before it is enabled for the firm. Nothing is sent to the real Granola, but **the notes it files are real notes on your investors**, so delete them afterwards.

1. Open [**Integrations**](/integration_connections) and click **Try a simulated connection** on the Granola card. If the card shows **Connect** instead, open **Simulators** at the top of the page.
2. On the connection, click **Open console** and add a meeting with one of your approved contacts as an attendee.
3. Go back to the connection and click **Sync now**, then open its **Meetings** tab.

---

## Frequently Asked Questions

### Navigation and getting there

**Where do I see the meetings read from Granola?**
Open [**Stakeholders → Granola Meetings**](/integrations/granola/meetings) in the sidebar, or the **Meetings** tab of the Granola connection. Company admins see the meetings of every Granola connection of the firm; everyone else sees those of their own connection.

**Why don't I see Granola Meetings in the sidebar, or get access denied?**
The page opens only when there is a Granola connection you may see. If you are a company admin, connect Granola from [**Integrations**](/integration_connections) first. If you aren't, connect your own from **My profile**; the firm's workspace meetings are shown to company admins only.

**Where do I connect Granola?**
A company admin connects the firm's workspace from the Company menu → [**Integrations**](/integration_connections). Anyone who works at the firm connects their own account from the **Granola** card on **My profile**.

**Why don't I see the Granola card on My profile?**
Granola must be switched on for your firm, and you must be working in your own firm, not as an investor or as an advisor visiting another firm. It is also hidden while CapHive support is signed in as you.

### Creating, updating and managing Granola notes

**How do I connect Granola for the whole firm?**
As a company admin, create a workspace API key in Granola (**Connect › Workspace API keys**). Then open [**Integrations**](/integration_connections), find **Granola**, click **Connect** and paste the key. CapHive checks it with Granola before saving anything.

**How do I connect my own Granola account?**
Open **My profile**, find the **Granola** card and click **Connect**, then paste an API key from your Granola (**Connect › API keys**). You don't need to be a company admin. Your private notes are then included in the notes CapHive files, so read **What colleagues can see** on that page first.

**How do I get Granola enabled for my firm?**
A company admin opens [**Integrations**](/integration_connections) and clicks **Ask to enable** on the Granola card. CapHive support switches it on. Until then you can try a simulated connection.

**How do I file a Granola meeting that is waiting for review?**
On [**Granola Meetings**](/integrations/granola/meetings), open **To review**. Tick the right suggestions and click **File**, or click **Choose…** to pick other investors. Each chosen investor gets its own note.

**How do I file a Granola meeting that was ignored?**
Add the attendee as a contact (Stakeholder User) of the investor and have the contact approved. Then open **Ignored** on [**Granola Meetings**](/integrations/granola/meetings) and click **Re-match** on the meeting, or **Re-match all**. It is filed if one investor matches now.

**How do I file one Granola meeting on several investors?**
Under **To review**, tick each suggested investor and click **File**, or click **Choose…** and pick them. Each investor gets its own note with the same summary. This is possible only while the meeting waits for review, not after it is filed.

**How do I move a Granola note filed on the wrong investor?**
A filed meeting can't be moved. Delete the note, which isn't created again, and add a note to the right investor yourself. If a contact is recorded on the wrong investor, correct that too, so that the next meeting is filed correctly.

**How do I stop a Granola meeting from being filed?**
Click **Discard** on a meeting under **To review**; it stays discarded even if it changes in Granola. A meeting with one investor's contact on it is filed by itself, so delete its note if you don't want it. It doesn't come back.

**How do I read new Granola meetings now instead of waiting?**
Open the Granola connection and click **Sync now**. The result appears on its **Activity** tab, for example "1 to review · 2 ignored".

**Are there bulk actions for Granola Meetings?**
There is no Bulk Actions menu. **Re-match all** on the **Ignored** tab checks the ignored meetings again, up to the newest 500 of each connection. Meetings under **To review** are filed or discarded one at a time.

### Why use Granola with CapHive

**Why connect Granola to CapHive?**
Meeting notes reach the investor's record by themselves, with the date, the contact and a link to the meeting. The whole team sees what was last discussed with an investor, and nobody copies summaries by hand.

**Why would I connect my own Granola when the firm already has?**
The workspace key reads only meetings shared with the workspace, and never your private notes. Your own key reads your meetings with your private notes. When both read the same meeting there is still one note, and your connection keeps it up to date.

**Why does CapHive ask me to review some Granola meetings?**
So that a summary never lands on the wrong investor. CapHive files a meeting by itself only when the attendees' email addresses point to exactly one investor. When it isn't certain it suggests investors and waits for you.

### What happens when I …

**How does CapHive decide which investor a Granola meeting belongs to?**
It compares the attendees' email addresses with your approved investor contacts (Stakeholder Users) and your investors' primary emails. One investor: the note is filed. Several investors, or only a matching email domain: it waits under **To review**. Nobody known: it is ignored. The title and the summary are never used.

**Can Granola notes be filed on a deal, fund or portfolio company?**
No. Granola meetings are filed on investors (stakeholders) only. Add a note to another record yourself.

**What happens when I connect Granola?**
CapHive checks the key, saves it encrypted and starts the first sync. It reads the meetings of the last 90 days that have a summary, then new and changed ones about every 15 minutes. The connect is recorded in [Security Events](/security_events).

**What happens when I file a Granola meeting?**
Each chosen investor gets a note with the meeting's title, summary, date and Granola link, tagged `granola`. The meeting moves to **Filed** with your name under **Filed by**. The investor's last interaction date moves to the meeting's date when that is later. No one is emailed.

**What happens when I discard a Granola meeting?**
It moves to **Discarded** and no note is made. It stays discarded even if the meeting changes in Granola, and it can't be brought back. Nothing changes in Granola.

**What happens when a meeting changes in Granola after it was filed?**
The note in CapHive is updated at the next sync, unless someone edited its text or date in CapHive. An edited note is never overwritten, and a deleted note is never created again.

**What happens when a meeting is deleted in Granola?**
The note in CapHive stays. Delete it in CapHive if you no longer want it.

**Who can read my private Granola notes in CapHive?**
Only your own key reads your private notes. Once a meeting is filed, everyone who can see that investor's notes can read them. If you don't want that, don't connect your own key; the workspace key never includes private notes.

**Who is the author of a Granola note?**
The meeting's owner in Granola, when they have a login at your firm. Otherwise it is the person who connected Granola, and the note still names the owner.

**Does CapHive change anything in Granola?**
No. CapHive only reads from Granola. Editing or deleting a note in CapHive changes nothing there, and disconnecting only erases the key in CapHive; revoke the key in Granola yourself.

**What happens when I pause Granola?**
CapHive stops reading at once, and waiting meetings can't be filed or re-matched until you resume. After **Resume**, the meetings that were added or changed meanwhile are read.

**What happens to imported notes when Granola is disconnected?**
They stay on the investors, and so does the Activity history. If the firm has another Granola connection that can read the same meetings, it takes them over at its next sync. Meetings held by no working connection can't be filed or re-matched.

**What happens when someone with their own Granola connection leaves the firm?**
CapHive stops reading it as soon as their login is switched off; Activity shows **Skipped**. Their notes stay. A company admin should open the connection and click **Disconnect**, which erases the key.

**What happens when Granola refuses the key?**
The connection moves to **Needs reconnecting** with Granola's reason, and reading stops. One alert goes to the company admins, or only to you when it is your own connection. Click **Reconnect** and paste a new key; the meetings missed meanwhile are then read.

### Troubleshooting and edge cases

**Why is a Granola meeting missing from CapHive?**
Check that it has a summary in Granola, was created in the 90 days before you connected or later, and can be read by the connected key. Then look under **Ignored** on [**Granola Meetings**](/integrations/granola/meetings): nobody on it was a known contact. A new meeting can take about 20 minutes to arrive; **Sync now** reads at once.

**Why did a Granola meeting go to To review instead of being filed?**
Its attendees belong to several investors, only the email domain matches, or the note's author can't add notes to that investor. The reason is shown on the meeting's row under **Why it is here**.

**Why was a Granola meeting ignored when I know the investor?**
The attendee's address isn't an approved contact of that investor, or they used a public address such as gmail.com. Check the contact's email address and that the contact is approved, then click **Re-match** on the **Ignored** tab.

**Why was a Granola meeting with two investors filed on only one?**
Only one of them was a known contact. Once somebody on the meeting is known exactly, addresses that match only by email domain aren't looked at. Add the other person as an approved contact for the next meeting, and add this note to the other investor yourself.

**Why didn't my note change when the summary changed in Granola?**
Someone edited the note's text or date in CapHive, so it is kept as it is, or its contact is no longer a contact of that investor. A note with a partner's private notes is updated only by that partner's own connection.

**Why does it say "Granola rejected this API key"?**
The key is wrong, incomplete or revoked. Copy it again from Granola, or create a new one; a key starts with "grn_". Nothing was saved, so you can simply try again.

**Why does it say "Granola is already connected"?**
A firm has one workspace connection at a time, and each person has one of their own. To use a different key, open the existing connection and disconnect it first, then connect again.

**Why can't I find an investor under Choose…?**
Only the investors you have access to are listed. Ask a company admin to file the meeting, or to give you access to the investor.

---

## Related Guides

- [Integrations](integrations_user_guide): connection health, Activity, alerts and the other systems you can connect.
- [Stakeholders](../investors_user_guide): the investors that Granola notes are filed on.
- [Investor Access](../investor_access_tutorial): adding and approving the contacts that meetings are matched on.
- [Security Events](../security_events_user_guide): where connects and disconnects are recorded.
