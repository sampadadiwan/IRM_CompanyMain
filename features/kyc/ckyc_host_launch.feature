Feature: Launching a fund's CKYC host
  CERSAI whitelists the host's Elastic IP, so launching must reuse it and never replace it by accident.

  Scenario: A fund that already has its Elastic IP keeps it
    Given a fund's CKYC host already exists with a whitelisted Elastic IP
    When I create the fund's CKYC host
    Then the existing Elastic IP is reused
    And no Elastic IP is allocated and no instance is launched

  Scenario: An existing host gets the tinyproxy port opened to the app servers
    Given a fund's CKYC host already exists with a whitelisted Elastic IP
    When I create the fund's CKYC host
    Then port 8888 is opened on its security group to the app servers only

  Scenario: A dry run changes nothing
    Given a fund's CKYC host already exists with a whitelisted Elastic IP
    When I dry run creating the fund's CKYC host
    Then nothing is changed in AWS

  Scenario: No Elastic IP for the fund stops the run
    Given no Elastic IP is tagged for the fund
    When I create the fund's CKYC host
    Then the run stops because the IP would need whitelisting
    And nothing is changed in AWS

  Scenario: A new Elastic IP can be asked for
    Given no Elastic IP is tagged for the fund
    When I dry run creating the fund's CKYC host with a new IP allowed
    Then the run would allocate a new Elastic IP

  Scenario: A new host installs tinyproxy on first boot
    When I read the first-boot script for a new CKYC host
    Then it installs tinyproxy before Docker
    And it is a valid shell script
