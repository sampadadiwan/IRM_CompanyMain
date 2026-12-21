# Setting up an advisor to onboard LPs into a fund

A note for the business: customer success, fund admins and account managers.

## In one minute

| Question | Answer |
|---|---|
| What is it? | A fund can let an **advisor from another firm** bring LPs into **that one fund**, using the same Onboard Stakeholder wizard or onboarding sheet the fund's own team uses. |
| What can the advisor see? | **Only the LPs they advise.** Not the fund's commitments, documents, investors, or other funds. |
| What does the fund give them? | One permission on one fund: **Onboard**. Nothing else. |
| Who becomes the LP's advisor? | The advisor who onboarded it, unless they pick a colleague or switch it off. |
| Are there approvals or emails? | No approval and no commitment email or alert for what the advisor onboards. The KYC email behaves exactly as it does today. |
| Can it be taken back? | Yes, any time. LPs already onboarded **stay with the advisor**. |

## Key terms

| Term | Meaning |
|---|---|
| **Fund company** | The firm that runs the fund (for example Alpha Capital). It owns the fund and all its data. |
| **Advisor firm** | A separate firm whose users have the investor advisor role (for example Wealthwise Advisors). |
| **Onboard** | The fund-level permission. It only lets the advisor reach the onboarding screens for that fund. It is not Create, Read, Update or Delete. |
| **Onboarding Partners** | The fund screen where the fund company gives, lists and removes Onboard. |
| **Onboard LPs** | The advisor's own menu item and page, listing the funds that have given them Onboard. |

## The process

```mermaid
flowchart TD
    A["1. Advisor has a login<br/>in their own advisor firm"] --> B["2. Fund admin opens the fund<br/>Actions > Onboarding Partners"]
    B --> C["3. Types the advisor's email<br/>Give Onboard"]
    C --> D["4. Advisor signs in<br/>sees Onboard LPs in the menu"]
    D --> E{"How many LPs?"}
    E -->|One| F["Onboard one LP<br/>(the wizard, fund already chosen)"]
    E -->|Many| G["Upload a sheet<br/>(for that fund, no Fund column needed)"]
    F --> H["LP, KYC and commitment created in the fund company<br/>advisor is the LP's investor advisor"]
    G --> H
    H --> I["Advisor sees only the LPs they advise"]
    B -.->|"Later"| J["Remove Onboard<br/>LPs already onboarded stay with the advisor"]
```

## Step by step

### Before you start (the business checks)

| Check | Why |
|---|---|
| The advisor already has a CapHive login in **their own firm**, with the investor advisor role. | You cannot grant Onboard to an email with no advisor login. The screen says "No advisor found with that email". |
| The advisor is **not** a user of the fund company. | Fund staff already have the wizard through their own permissions. |
| You are a fund admin who can edit the fund. | Only someone who can edit the fund can give or remove Onboard. |

### Giving Onboard (fund admin)

1. Open the fund and choose **Actions > Onboarding Partners**.
2. Type the advisor's email and choose **Give Onboard**.
3. The advisor appears in the list. Nothing else changes for them: no fund data is opened up.
4. Tell the advisor. They will see **Onboard LPs** in their menu on their next page load.

### What the advisor does

| Task | How |
|---|---|
| One LP | Onboard LPs > the fund > **Onboard one LP**. The fund is fixed and the commitment is always created. Step 6 shows the advisor as the investor advisor already. |
| Many LPs | Onboard LPs > the fund > **Upload a sheet**. The sheet is for that fund alone, so the **Fund column is optional**. A row that names a different fund fails and is not imported. |
| Give an LP to a colleague | On the advisor step, type a colleague's email. The colleague must already have a login in the **advisor's own firm**. No new login or firm is created. |
| Leave themselves out | Switch the advisor step off. The wizard warns that they will no longer see that LP. |

### Removing Onboard (fund admin)

Open **Onboarding Partners** and choose **Remove Onboard** on the advisor's row. They lose the menu item and cannot start a new LP or sheet. The LPs they already onboarded stay with them.

## Worked example

Alpha Capital runs **Alpha AIF I** and **Alpha AIF II**. It wants Priya Nair of Wealthwise Advisors to bring in her clients, for Alpha AIF I only.

| Step | Who | What happens |
|---|---|---|
| 1 | Meera, Alpha Capital fund admin | Alpha AIF I > Actions > Onboarding Partners > `priya@wealthwise.example` > Give Onboard. |
| 2 | Priya | Signs in. Her menu now has **Onboard LPs**. It lists Alpha AIF I under Alpha Capital. It does **not** list Alpha AIF II. |
| 3 | Priya | Onboard one LP > Rahul Mehta. The fund is Alpha AIF I and cannot be changed. She finishes the wizard. |
| 4 | System | Rahul, his KYC and his commitment are created in **Alpha Capital**. Priya is his investor advisor. No approval, no commitment email. |
| 5 | Priya | Is taken into Rahul's view. She sees Rahul and his KYC, nothing else of Alpha AIF I. Opening other Alpha pages shows Access Denied. |
| 6 | Priya | Uploads a sheet of 40 more LPs from Onboard LPs. Every row goes into Alpha AIF I. |
| 7 | Meera | Later removes Onboard. Priya's menu item goes. Her 41 LPs stay with her. |

## What the business should expect

| Situation | What happens |
|---|---|
| Advisor tries a fund that did not give Onboard | Refused. The fund company's Security Events screen records "Onboarding refused". |
| Advisor's sheet lists a fund name | If it is not the fund they uploaded for, that row fails with "this upload is for Alpha AIF I". |
| Advisor wants to edit or delete an upload | Not allowed. Fund staff do that. |
| The LP name already exists in the fund company | The wizard says the name is taken. It does not say who or link to it. |
| Fund admin gives or removes Onboard | Recorded on the fund company's Security Events screen as "Onboard given" or "Onboard removed". |

## FAQ

**Why can't I give Onboard through the normal Access Rights screen?**
Onboard is a deliberately separate permission so that a grant to an outside advisor can never carry Create, Read or Update by accident. It is only given on Onboarding Partners, and the normal Access form never changes it.

**Does the advisor see the fund's documents or get fund emails?**
No. An Onboard-only grant is not treated as access: it is not copied to the fund's data room or approvals and the advisor is not a recipient of the fund's notifications.

**What if the advisor's colleague has no login yet?**
They cannot be named as the LP's advisor. The colleague needs a login in the advisor's firm first.

**Can fund staff use this?**
Fund staff keep using the wizard through their normal permissions. Onboard is for outside advisors.

**Where is the full design?**
`openspec/changes/advisor-lp-onboarding/` (design, spec and QA checklist).
