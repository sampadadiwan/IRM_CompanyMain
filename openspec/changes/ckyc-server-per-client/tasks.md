# Tasks

> **Phase gate:** a phase ends with its feature file, a UI review (or "no screens changed"), an N+1 check under Prosopite and a green run. Do not start the next phase until they pass.

> **Running cucumber here:** one worker only, and preload the sqlite db first with the same number:
> `N=$RANDOM; RAILS_ENV=test TEST_ENV_NUMBER=$N bin/rails db:test:load_schema && RAILS_ENV=test TEST_ENV_NUMBER=$N bundle exec cucumber <feature>`.
> Check `git status db/` afterwards.

## 1. Server IP on the connections

- [x] 1.1 Migration adding `server_ip` to `ckyc_connections` and `kra_connections`, with the fill from `CKYC_EGRESS_PROXY` for blank rows (lld › Schema Detail). Verify: `db/schema.rb` has both columns, and `ruby bin/sync_schema_test.rb` puts them in `db/schema_test.rb`
- [x] 1.2 Confirm the Capistrano migrate step runs with `.env.<stack>` loaded, which D4 depends on. Verify: cite the config that loads it; if it doesn't, change D4 and the post-deploy step before going on
- [x] 1.3 `WithServerIp` concern: presence, private IPv4, another client's IP, mismatch on create, sibling sync and status reset on change; include it in both models (lld › Method Contracts, Transactions). Verify: scenarios E1, E2, E3, X3, X4, X5 pass
- [x] 1.4 Add the field and its tooltip to both Administrate dashboards, form and show; hidden for CKYC under 2.0 (design › card ①). Verify: both forms show it in the browser
- [x] 1.5 Give existing test setups a server IP: the `:kra_connection` factory and the steps that create a `CkycConnection` (lld › Test Plumbing). Verify: `features/kyc/kra_direct_connection.feature` is green
- [x] 1.6 Write `features/kyc/ckyc_server_per_client.feature` with H1, H2, E1, E2, E3, E4, X1, X2, X3, X4, X5, X6, one scenario per ID with its ID comment
- [x] 1.7 UI review: screenshot both forms and both show pages, including a refused save, against the screens as they are today
- [x] 1.8 N+1 check: run the feature with `PROSOPITE=1`, fix any N+1 in this change's code
- [x] 1.9 Run `features/kyc/ckyc_server_per_client.feature` green before starting phase 2

## 2. Requests go through the client's server

- [x] 2.1 `Ckyc::Cersai::Transport` takes the server IP and refuses a blank one before opening a socket; `Gateway` passes `connection.server_ip` (lld › Method Contracts). Verify: H3 and H5 pass
- [x] 2.2 `Kra::Cvl::Transport` takes its proxy from `connection.server_ip`, same refusal. Verify: H4 and H6 pass
- [x] 2.3 `usable?` on both models requires `server_ip`. Verify: X7 shows "CKYC isn't set up for this fund yet." and X8 goes through Digio
- [x] 2.4 Rewrite the existing E38 step in `ckyc_direct_transport.feature` to set the connection's IP instead of the env var. Verify: that feature is green
- [x] 2.5 Add H3, H4, H5, H6, E5, X7, X8, X9 to `features/kyc/ckyc_server_per_client.feature`
- [x] 2.6 UI review: no screens changed in this phase
- [x] 2.7 N+1 check: run the feature with `PROSOPITE=1`, fix any N+1 in this change's code
- [x] 2.8 Run `ckyc_server_per_client.feature`, `ckyc_direct_transport.feature` and `ckyc_direct_lookup.feature` green, one after another, before starting phase 3

## 3. Down check per server

- [x] 3.1 `ProxyCheck.failure(server_ip)`, and `CkycProxyCheckJob` looping over distinct server IPs with failure state per IP (lld › Background Jobs). Verify: H7, E6, E7, E9 pass
- [x] 3.2 `CkycOpsMailer` down and recovered emails name the clients and the IP, subjects as in the proposal. Verify: E8 and X10 pass
- [x] 3.3 `bin/rails ckyc:proxy:check` prints one line per server: client, IP, OK or the error. Verify: run it locally against two connections
- [x] 3.4 `ckyc:host:create` closes by printing "Server IP for the client's connections: <private ip>". Verify: `features/kyc/ckyc_host_launch.feature` is green
- [x] 3.5 Update `docs/operations/ckyc_direct_infra_setup.md` and `docs/operations/kra_direct_setup.md` for a server per client. Verify: neither tells the reader to set `CKYC_EGRESS_PROXY` for a new client
- [x] 3.6 UI review: no screens changed in this phase
- [x] 3.7 N+1 check: run `features/kyc/ckyc_proxy_check.feature` with `PROSOPITE=1`, fix any N+1 in this change's code
- [x] 3.8 Extend `features/kyc/ckyc_proxy_check.feature` to cover H7, E6, E7, E8, E9, X10 and run it green before starting phase 4

## 4. Whole-change checks

- [x] 4.1 Coverage: every H/E/X ID in design.md has exactly one `# <ID> —` scenario in the two feature files, and every such comment has an ID row
- [x] 4.2 Security checklist: each of the 24 rows in design.md's Security table is implemented as written and its test is green (or its `N/A` still holds); Brakeman and bundler-audit clean for the change
- [x] 4.3 `bundle exec rubocop` clean on the changed Ruby files
- [x] 4.4 Write `post_deploy_steps/ckyc-server-per-client.md` from design.md's Post-deploy steps; run `bin/rails post_deploy:lint` and `features/core/post_deploy_steps.feature` green
- [ ] 4.5 (Someone with production AWS admin, not the apply agent) Raise the production Elastic IP limit per [prod-eip-limit.md](prod-eip-limit.md). Independent of the code, can be done now
- [ ] 4.6 (After a staging deploy) Run the `second-server-test` step: second staging server, two clients, confirm from both tinyproxy logs that each client's requests use only its own server; then delete the test server and release its Elastic IP
- [ ] 4.7 (QA, not the apply agent) Run [qa-checklist.md](qa-checklist.md) on staging and record the sign-off
