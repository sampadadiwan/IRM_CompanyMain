# Post-deploy steps — ckyc-server-per-client

Each client's CKYC and KRA requests now leave through the client's own server, named by **Server IP** on its CKYC and
KRA connections. The deploy's migration fills that field on existing connections from `CKYC_EGRESS_PROXY`, so these
steps confirm it did. Design: `openspec/changes/archive/2026-12-24-ckyc-server-per-client/design.md`.

Only this release's migration read `CKYC_EGRESS_PROXY`; the app does not. The variable was removed from the env files
once the migration had run on staging and production.

## staging_in

### check-server-ips-staging — Check every connection has its server
On the app server:
```
cd ~/IRM/current && RAILS_ENV=staging bundle exec rails ckyc:proxy:check
```
Done when every line ends in `OK` and no line says `no server IP`. If a client shows no IP, open its connection in
Admin, enter the private IP of its CKYC host (`config/ckyc/<code>/hosts.yml`, Exponentia on staging is `10.0.1.162`)
and click **Test connection**.

### second-server-test — Prove that two clients use two servers
1. Create a second server for a test client: `bin/rails ckyc:host:create CLIENT=<code> ENV_NAME=staging.in EXECUTE=1`.
2. Put a test key and certificate on the new server and back them up, following "Put the key and certificate on the
   fund's server" in `docs/operations/ckyc_direct_infra_setup.md`. This is also the first real run of that procedure.
3. In Admin, give a test client a UAT CKYC connection with that key and the Server IP the command printed.
4. Watch both servers: `sudo tail -f /var/log/tinyproxy/tinyproxy.log`.
5. Click **Test connection** on the test client, then on Exponentia. The new server's IP isn't whitelisted at CERSAI,
   so its test fails on the IP. That is fine: what matters is which log the request appears in.

Done when each client's request appears only in its own server's log. Afterwards delete the test connection, terminate
the test server and release its Elastic IP.

## production_in

### eip-limit — Raise the Elastic IP limit
Follow `openspec/changes/archive/2026-12-24-ckyc-server-per-client/prod-eip-limit.md`. Each new client's server needs one Elastic IP.
Done when the applied quota is 20 or more. Can be done before this deploy.

### check-server-ips-production — Check every connection has its server
On **each** app server:
```
cd ~/IRM/current && RAILS_ENV=production bundle exec rails ckyc:proxy:check
```
Done when every line ends in `OK` and no line says `no server IP`. If a client shows no IP, open its connection in
Admin, enter the private IP of its CKYC host (`config/ckyc/<code>/hosts.yml`, Exponentia in production is `10.0.1.111`)
and click **Test connection**.

## production_us

### us-none — Nothing to do
CKYC and KRA are India only. Read and answer `done`.
