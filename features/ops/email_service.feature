@rack_test @ops
Feature: Email leaves from the region the server runs in
  Live servers keep sending by SMTP with the settings in .env. A server in a recovery region whose
  email is ready sends through Amazon's email API in that region. Until it is ready it uses the live
  region's, as before.

  Scenario Outline: How each server sends
    Given the settings of "<environment>"
    And email in the recovery region is "<state>"
    When a server in "<region>" works out how to send email
    Then it sends by "<via>" through "<through>"
    And its bounce tracking is "<tracking>" and the email check is "<grade>"

    Examples:
      | environment   | state     | region     | via  | through    | tracking                                  | grade |
      | production.in | ready     | ap-south-1 | smtp | ap-south-1 | caphive-production-in                     | ok    |
      | production.us | ready     | us-east-1  | smtp | us-east-1  | caphive-production-us                     | ok    |
      | production.in | not ready | ap-south-2 | smtp | ap-south-1 | caphive-production-in                     | warn  |
      | production.in | ready     | ap-south-2 | api  | ap-south-2 | irm-bounce-tracking-ap-south-2-production | ok    |
      | production.us | ready     | us-east-2  | api  | us-east-2  | irm-bounce-tracking-us-east-2-production  | ok    |

  Scenario: The same email reaches everyone through the API
    When an email to "lp@example.com", copied to "cc@example.com" and hidden to "bcc@example.com", is sent through the API
    Then Amazon is asked to deliver it to all three
    And the message is complete, names its bounce tracking and does not reveal "bcc@example.com"

  @stub-ses-signature
  Scenario Outline: Bounce reports are accepted from this environment's regions only
    Given this server is a live "production.in" server
    When a bounce report arrives from the topic "<topic>"
    Then it is answered with <status>

    Examples:
      | topic                                                                          | status |
      | arn:aws:sns:ap-south-2:825199636520:irm-ses-notifications-ap-south-2-production | 200    |
      | arn:aws:sns:us-east-2:825199636520:irm-ses-notifications-us-east-2-production   | 403    |
      | arn:aws:sns:ap-south-2:999999999999:irm-ses-notifications-ap-south-2-production | 403    |

  Scenario Outline: Readiness says what is missing before an outage
    When readiness compares live domains "a.com, b.com" with "<recovery>", approval "<approval>", tracking "<tracking>", switched "<switched>"
    Then the email readiness is "<grade>" mentioning "<says>"

    Examples:
      | recovery     | approval | tracking | switched | grade | says                    |
      | a.com, b.com | yes      | yes      | on       | ok    | 2 domains               |
      | a.com        | yes      | yes      | on       | fail  | not set up there: b.com |
      | a.com, b.com | yes      | no       | on       | fail  | bounce tracking         |
      | a.com, b.com | no       | yes      | off      | warn  | test mode               |
