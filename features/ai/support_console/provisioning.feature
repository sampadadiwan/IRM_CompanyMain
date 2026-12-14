# Support Console — the provisioning rake tasks (lib/tasks/support_console/*.rake), the parts that can
# be checked without AWS. Worked examples: openspec/changes/archive/2026-10-22-support-console/design.md#worked-examples
@support_console @ai
Feature: Support Console provisioning

  # X32 — Error case: production.in and production.us share an AWS account, so a REGION override that names the other region is refused
  Scenario: REGION override refused on production
    When the provisioning region is worked out for "production.in" with REGION "us-east-1"
    Then it is refused with "share an AWS account"
    When the provisioning region is worked out for "production.in" with REGION "ap-south-1"
    Then the region is "ap-south-1"
    When the provisioning region is worked out for "production.us" with REGION ""
    Then the region is "us-east-1"
    When the provisioning region is worked out for "staging.in" with REGION "us-east-1"
    Then the region is "us-east-1"

  # H25 — Happy path: the replica gets a group of its own for the support machine, beside the one the app uses
  Scenario: The replica's own security group
    Given the primary and the replica share the security group "sg-app"
    When the replica's own security group is set up
    Then the replica's security groups become "sg-app, sg-new"

  # E75 — Edge case: a replica that already has one is left alone
  Scenario: The replica already has its own security group
    Given the replica also has the security group "sg-own"
    When the replica's own security group is set up
    Then the replica's security groups are not changed
