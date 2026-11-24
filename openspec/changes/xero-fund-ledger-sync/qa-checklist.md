# QA checklist — xero-fund-ledger-sync

- [ ] Ledger on for a staging fund; connect a simulated Xero from Ledger settings.
- [ ] Map two expense/income accounts From Xero and one capital account To Xero; set both clearing accounts.
- [ ] Sync now: an inbound journal waits for approval; the connecting admin cannot approve it; another admin can.
- [ ] Console › Manual journals shows the outbound journal; amounts match the ledger.
- [ ] Change an amount in the console's monthly amounts; sync: the waiting journal updates (or a correction appears).
- [ ] Set a lock date in the console's Organisation; sync: that month fails with Xero's message, others succeed.
- [ ] Reconcile tab shows zero differences after both sides settle.
- [ ] Showcase "Fund books both ways" passes.
