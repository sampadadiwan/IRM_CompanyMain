# HubSpot setup for a firm (the CapHive commitment object)

CapHive keeps one **CapHive commitment** record per fund commitment, associated with each matched LP's company. A
HubSpot super admin at the firm creates the custom object once. Custom objects need a HubSpot **Enterprise**
subscription (any hub). Until the object exists, CapHive can still match investors and fetch won deals; sending
figures fails with "Create the CapHive commitment object in HubSpot first".

Design: `openspec/changes/crm-connectors-hubspot-dynamics/` (decisions A1, A2).

## 1. Create the object

Settings › Data Management › Objects › Custom Objects › **Create custom object**:

| Setting | Value |
|---|---|
| Object name (singular / plural) | CapHive commitment / CapHive commitments |
| Internal name | `caphive_commitment` (CapHive addresses it as `p_caphive_commitment`) |
| Primary display property | CapHive id |
| Associations | Companies |

## 2. Add the properties

| Label | Internal name | Field type | Notes |
|---|---|---|---|
| CapHive id | `caphive_id` | Single-line text, **Require unique values** | CapHive writes by this (`CH-<commitment id>`) |
| Fund | `fund` | Single-line text | |
| Folio | `folio` | Single-line text | |
| Currency | `currency` | Single-line text | the fund's currency, e.g. INR |
| Committed | `committed` | Number | major units |
| Called | `called` | Number | |
| Paid | `paid` | Number | verified payments |
| Unfunded | `unfunded` | Number | committed − called |
| Distributed | `distributed` | Number | |
| CapHive link | `caphive_url` | Single-line text | opens the commitment in CapHive |

The company link is not a property: CapHive **associates** each new record with the LP's company, so the records show
in the company's right-hand sidebar (add the CapHive commitments card to the company record view).

## 3. Connect

Settings › Integrations › HubSpot › **Connect**. HubSpot asks which account (portal) and to allow CapHive's scopes:
companies, contacts, deals and owners (read), custom objects (read and write), and their schemas (read). The person who
connects needs permission to install apps. Reconnecting must use the **same** portal; a sign-in to another portal is
refused.

## 4. Check from CapHive

Integrations › HubSpot › Matches › **Check again** shows "Installed".

## Matching, Fields and won deals

- **Matches.** Suggest pairs investors with companies of the same name; on the Fields tab you can add keys first:
  CapHive investor id or tax id in a company property (e.g. `pan`), or a contact's email. Nothing is matched until
  confirmed.
- **Fields tab.** Point figures at another object with a unique property, or rename the properties. Save checks each
  property against HubSpot first ("caphive_note is a text field; Paid needs a number field").
- **Won deals.** By default deals whose `dealstage` is `closedwon`, read hourly and on Sync now, with the deal's primary
  company and owner, into the Review tab. A firm whose won stage has another internal value (a custom pipeline) sets it
  on the Fields tab.

## Two-way: keeping HubSpot honest

> openspec/changes/crm-two-way-read-back (the same rules as Salesforce's, salesforce-two-way-sync)

- **CapHive owns the figures it sends** (committed, called, paid, unfunded, distributed, link). Every hourly sync
  reads the CapHive commitment records back by `caphive_id`; a property someone **edited** in HubSpot, or a record
  someone **deleted**, is sent again (a recreated record is associated with the LP's company again). Activity's pass
  entry says so, e.g. "1 edited, 1 deleted in HubSpot, put right (paid)". HubSpot answers numbers as text, so
  `1000` and `1000.0` are the same figure.
- **Put right edits made in HubSpot** (connection › Attributes) switches the correction off; edits are then only
  counted in Activity.
- **Companies gone:** a matched company deleted or merged in HubSpot is unmatched, and the admins get one alert
  ("1 HubSpot Company to match again"). Match the investor again on the Matches tab.
- **Resend all figures** (connection actions) sends every matched record again, even unchanged ones.
- No extra scopes: the read back uses the companies and custom-object read scopes CapHive already asks for.

**Q: Why did HubSpot change my edit to a CapHive figure back?**
CapHive is the record for the figures it sends; the next sync puts them back. Change the figure in CapHive, or switch
off "Put right edits made in HubSpot" on the connection.

**Q: Why are an investor's figures no longer sent to HubSpot?**
Their company was deleted, or merged into another, in HubSpot, so CapHive unmatched it (admins were alerted). Match
them again on the Matches tab and click Send all figures.

## Limits CapHive respects

HubSpot allows about 110 requests per 10 seconds per app and portal. CapHive sends up to 100 records per request and,
when HubSpot answers "too many requests", waits and retries (Activity shows the attempts).

## What CapHive never does

- Create, edit or delete companies, contacts or deals.
- Delete CapHive commitment records (after Disconnect they stay, as the firm's data).
- Use company properties for figures (an LP with two commitments would overwrite one with the other).
