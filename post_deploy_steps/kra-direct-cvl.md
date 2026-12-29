# Post-deploy steps — kra-direct-cvl

A fund's KRA lookups can now go straight to CVL KRA with the fund's own CVL login. Deploying changes nothing by itself:
every fund stays on Digio until its connection is added and tested (the last production_in step). To take a fund back
to Digio, delete its connection in Admin › KRA connections.

Full steps: `docs/operations/kra_direct_setup.md`. Design: `openspec/changes/archive/2026-12-24-kra-direct-cvl/design.md`.

## production_in

### proxy-allow-cvl — Let the CKYC host's proxy reach CVL
tinyproxy allows only named hosts, and CVL's two are new in the script. From the IRM folder, with one argument per app
server (their private IPs, the same ones as when the proxy was installed):
```
ssh <ckyc-host> 'sudo bash -s -- <app1-private-ip> <app2-private-ip>' < config/ckyc/tinyproxy_setup.sh
```
It is safe to run again. Done when every check line says `OK`, including `reaches api.kracvl.com`.

### whitelist-ip — Whitelist our IP on the fund's CVL user
The fund's CVL admin edits the API user on CVL's site and adds `13.207.139.133`, the production CKYC host's IP. Leave
the IPs already on the user. Done when the IP is saved on the user.

### connect-fund — Add the fund's connection and test it
In Admin › KRA connections › New, pick the fund, environment **Live**, and paste the username, POS code, password, API
key and AES key CVL issued. Save, click **Test connection**, then run one real lookup for someone who has agreed to it.

This is the first real call to CVL. **Connected** switches the fund to CVL straight away, so do it with one fund first.
If the test or the lookup fails for a reason you can't fix, delete the connection: the fund is back on Digio. Never
paste the credentials into chat, a ticket or email.

Done when the status is Connected and the lookup shows the investor's record.

## staging_in

### staging-proxy-allow-cvl — Let the staging CKYC host's proxy reach CVL
The same command as production_in, on the staging CKYC host. To test a real lookup from staging, the staging host's IP
also has to be on the fund's CVL user (`docs/operations/kra_direct_setup.md`, step 1). Done when every check line says
`OK`.

## production_us

### us-none — Nothing to do
KRA is for India only.
