# E-signature stuck — not sent, not signed, failed, expired or rejected

Use this guide for "the investor did not get the document to sign", "why can't I send it for e-signature",
"it has been signed but still says Requested", "signing failed or expired".

## Step 1 — look at the document

Find the record (agreements are on the commitment), then call `list_record_documents`. On the document, read
**esign**: its status, why it was not sent, and each signer's status.

## Step 2 — what the status means

| Status | What it means | What to do |
|---|---|---|
| Not sent | It was never sent | Clear what not_sent_because lists, then Send For eSignatures |
| Requested, Sent or Inprogress | Waiting for at least one signer | Say who has not signed. See "Waiting for a signer" |
| Failed | The request could not be sent, or signing failed at the provider | Correct the cause, then Re-Send for eSignatures |
| Expired | Nobody finished in time | Re-Send for eSignatures |
| Cancelled or Voided | Someone stopped the request | Re-Send for eSignatures if it is still needed |
| Completed | Everyone signed | The signed copy is a separate document on the same record, tagged Signed |

### Not sent: the conditions

1. The document is approved.
2. Every signer has an email address.
3. The request has not expired or been cancelled.

### Waiting for a signer

- A signer marked as waiting for an earlier signer has not been asked yet: the document has "eSignatures Order" on,
  so each signer gets it only after the previous one signs. The person to chase is the earlier signer.
- A signer is Rejected: that signer refused. The document still reads Requested, so Re-Send is not offered yet:
  choose Cancel eSignatures first, then Re-Send for eSignatures.
- A signer says they signed but the page does not show it: choose Get eSignatures' updates, which asks the
  provider again. With Docusign it can be used once every 15 minutes.
- A signer says nothing arrived: check with the user that the signer's email on the Signatures tab is right.
  Never repeat the address yourself.

### Sent but Failed

With Digio or Zoho, a file that is too large is refused; with Docusign, only a PDF can be sent. The exact message
was shown to the person who sent it. If none of these fits, escalate: the provider's reply is not in your lookups.

## Where the buttons are

All are on the document's page › Signatures tab. Only the ones that apply now are shown:
Send For eSignatures, Get eSignatures' updates, Re-Send for eSignatures, Cancel eSignatures. Send Reminder and
Extend Expiry are offered only when the firm uses Zoho.

- Re-sending starts again: every signer signs again, including those who had signed. It needs the same as a first
  send: the document approved, and an email address for every signer.
- The Signatures tab is shown only when the document has signers. A document made from a template gets its signers
  from that template.

## How to answer

- Lead with who or what it is waiting for, naming the signer by their label.
- Then the one button to use, with the document as a link.
- Never give a signer's email address.
