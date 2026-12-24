@rack_test @ops
Feature: Each server keeps documents in the bucket of its own region
  A server rebuilt in the recovery region must not depend on the lost region for documents. It finds
  its own region at boot and picks the buckets from config/regions.yml. Backups are not affected.

  Scenario Outline: Live servers use exactly the bucket they use today
    Given the settings of "<environment>"
    When a server starts in its live region
    Then its documents and uploads use the bucket and region from .env

    Examples:
      | environment   |
      | production.in |
      | production.us |
      | staging.in    |
      | staging.us    |

  Scenario Outline: A recovered server
    Given the settings of "<environment>"
    And the recovery region is "<state>"
    When a server starts in "<region>"
    Then documents are in "<documents>" and uploads go to "<uploads>"
    And the region check is "<grade>"

    Examples:
      | environment   | state     | region     | documents                              | uploads                                        | grade |
      | production.in | ready     | ap-south-2 | docs.caphive.com.production.ap-south-2 | docs.caphive.com.production.ap-south-2-uploads | ok    |
      | production.in | not ready | ap-south-2 | docs.caphive.com.production            | docs.caphive.com.production                    | warn  |
      | production.us | ready     | us-east-2  | docs.caphive.us.production.us-east-2   | docs.caphive.us.production.us-east-2-uploads   | ok    |

  Scenario: A server in a region nobody listed does not start
    Given the settings of "production.in"
    Then starting a server in "eu-west-1" fails with "does not list"

  Scenario Outline: How a server learns its region
    Given a machine made by "<maker>" whose region file is "<file>"
    Then its region is "<region>"

    Examples:
      | maker      | file       | region     |
      | Amazon EC2 | ap-south-2 | ap-south-2 |
      | Dell Inc.  | missing    | none       |
      | Amazon EC2 | missing    | an error   |
      | Amazon EC2 | damaged    | an error   |

  # Puma's service sets no RAILS_ENV, Sidekiq's does: both must pick the same buckets
  Scenario: A web server without RAILS_ENV still uses its own region
    Given the settings of "production.in"
    And the recovery region is "ready"
    When a production process without RAILS_ENV starts in "ap-south-2"
    Then documents are in "docs.caphive.com.production.ap-south-2" and uploads go to "docs.caphive.com.production.ap-south-2-uploads"

  Scenario: Laptops and tests keep using .env
    Then this test run uses the bucket from .env
