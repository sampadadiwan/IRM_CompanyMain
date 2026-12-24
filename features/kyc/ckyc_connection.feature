# Parked CKYC 2.0 scenarios (restore-ckyc-1-0): uncomment to run them with CKYC_VERSION=2
# @ckyc-v2
# # CKYC 2.0 — connections (openspec/changes/archive/2026-12-24-ckyc-2-0-digio, business-rules § 1, phase 2)
# @ckyc-http
# Feature: CKYC connection per fund
#   As a CapHive admin
#   I want to connect each fund to its CapHive-hosted CKYC service and prove it works
#   So that CKYC is switched on only for funds whose connection CERSAI has approved
#
#   Background:
#     Given a CapHive super user "Ravi" is signed in
#     And a fund entity "Acme Capital" with FI code "IN13819"
#
#   # H1 — Happy path: create a UAT connection; the secret is masked
#   Scenario: Create a connection
#     When I add a CKYC connection for "Acme Capital" with:
#       | environment       | uat                        |
#       | re_id             | TBRC00369                  |
#       | service_url       | http://ckyc-acme.test:1431 |
#       | api_client_id     | acme-app                   |
#       | api_client_secret | s3cret-value               |
#     Then the page shows "Not tested"
#     And the page shows "••••••••"
#     And the CKYC connection for "Acme Capital" has status "Not tested"
#     And a "ckyc_connection.changed" security event is recorded for "Acme Capital" with change "created"
#
#   # H2 — Happy path: the test search succeeds
#   Scenario: Test passes
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     And the CKYC service answers searches
#     When I open the CKYC connection for "Acme Capital"
#     And I click "Test connection" on the connection
#     Then the page shows "Connected"
#     And the CKYC connection for "Acme Capital" has status "Connected"
#     And the connection test time is recorded
#
#   # H3 — Happy path: Enable CKYC with a Live, Connected connection
#   Scenario: Enable allowed with a Live connection
#     Given "Acme Capital" has a live CKYC connection that is "Connected"
#     When Enable CKYC is switched on for "Acme Capital"
#     Then Enable CKYC is saved for "Acme Capital"
#     And a "ckyc_connection.changed" security event is recorded for "Acme Capital" with change "ckyc_enabled"
#
#   # E1 — Edge case: the entity has no FI code
#   Scenario: Entity without an FI code
#     Given a fund entity "Acme Capital" without an FI code
#     When I try to save a CKYC connection for "Acme Capital" with service "http://ckyc-acme.test:1431"
#     Then the connection is refused with "Set the entity's FI code first"
#
#   # E2 — Edge case: a second connection for the same entity
#   Scenario: Second connection refused
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     When I try to save a CKYC connection for "Acme Capital" with service "http://ckyc-acme.test:1431"
#     Then the connection is refused with "This entity already has a CKYC connection"
#
#   # E3 — Edge case: Enable CKYC with only a UAT connection
#   Scenario: Enable refused without a Live connection
#     Given "Acme Capital" has a uat CKYC connection that is "Connected"
#     When Enable CKYC is switched on for "Acme Capital"
#     Then Enable CKYC is refused with "CKYC needs a tested Live connection first"
#
#   # E4 — Edge case: changing the service address needs a new test
#   Scenario: Changing the service resets the status
#     Given "Acme Capital" has a live CKYC connection that is "Connected"
#     When I edit the CKYC connection for "Acme Capital" setting "service_url" to "http://ckyc-acme2.test:1431"
#     Then the CKYC connection for "Acme Capital" has status "Not tested"
#
#   # E5 — Edge case: the secret is never shown back; no CERSAI secret or private key field
#   Scenario: Secret is never shown back
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     Then no page or JSON for the connection contains the API secret
#     And the connection form has no field for a consumer secret or private key
#
#   # E6 — Edge case: one alert 30 days before a certificate expires
#   Scenario: Expiry warning
#     Given "Acme Capital" has a live CKYC connection that is "Connected"
#     And "Acme Capital"'s CKYC signing certificate expires in 30 days
#     When the nightly CKYC certificate check runs
#     And the nightly CKYC certificate check runs
#     Then CapHive operations get 1 CKYC certificate email naming "Acme Capital" and "signing"
#     And the connection page shows "Expires in 30 days" for the signing certificate
#
#   # X1 — Error case: CERSAI has not approved the mTLS certificate yet
#   Scenario: Test fails because the certificate is not approved
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     And the CKYC service refuses the mTLS handshake
#     When I open the CKYC connection for "Acme Capital"
#     And I click "Test connection" on the connection
#     Then the page shows "Waiting for CERSAI to approve the mTLS certificate"
#     And the CKYC connection for "Acme Capital" has status "Failed"
#
#   # X2 — Error case: the hosted service does not answer
#   Scenario: Test fails because the service cannot be reached
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     And the CKYC service does not answer
#     When I open the CKYC connection for "Acme Capital"
#     And I click "Test connection" on the connection
#     Then the page shows "CapHive's CKYC service for this fund is not responding"
#     And the CKYC connection for "Acme Capital" has status "Failed"
#
#   # X3 — Error case: a service address outside the allowed CKYC hosts
#   Scenario: Service address not allowed
#     When I try to save a CKYC connection for "Acme Capital" with service "http://169.254.169.254"
#     Then the connection is refused with "Service URL is not an allowed CKYC host"
#
#   # X4 — Error case: CKYC outside the India region
#   @ckyc-region
#   Scenario: CKYC not offered outside India
#     Given the app runs in the US region
#     When I try to save a CKYC connection for "Acme Capital" with service "http://ckyc-acme.test:1431"
#     Then the connection is refused with "CKYC is only available in the India region"
#
#   # E49 — Edge case: staging uses Digio's UAT service, so a Connected UAT connection may be enabled there
#   @ckyc-uat
#   Scenario: Enable allowed with a UAT connection on staging
#     Given the app allows UAT CKYC connections
#     And "Acme Capital" has a uat CKYC connection that is "Connected"
#     When Enable CKYC is switched on for "Acme Capital"
#     Then Enable CKYC is saved for "Acme Capital"
#
#   # E50 — Edge case: a test passed against UAT says nothing about Live
#   Scenario: Switching to Live resets the status
#     Given "Acme Capital" has a uat CKYC connection that is "Connected"
#     When I switch the CKYC connection for "Acme Capital" to "live"
#     Then the CKYC connection for "Acme Capital" has status "Not tested"
#
#   # X41 — Error case: CERSAI refuses the service's login; Digio still sends "search_results": null
#   Scenario: Test fails when the registry refuses the service's login
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     And the CKYC registry refuses the service's login
#     When I open the CKYC connection for "Acme Capital"
#     And I click "Test connection" on the connection
#     Then the page shows "CKYC 2.0 token rejected"
#     And the CKYC connection for "Acme Capital" has status "Failed"
#
#   # E51 — Edge case: the test PAN isn't in CKYC; a "no record" answer still proves the path works
#   Scenario: Test passes when the test PAN is not found
#     Given "Acme Capital" has a uat CKYC connection that is "Not tested"
#     And the CKYC service answers searches with "No record found"
#     When I open the CKYC connection for "Acme Capital"
#     And I click "Test connection" on the connection
#     Then the CKYC connection for "Acme Capital" has status "Connected"
