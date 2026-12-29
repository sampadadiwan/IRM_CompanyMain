@rack_test @ops
Feature: The metrics exporter is really started on an app server
  The app sends its metrics to prometheus_exporter. While that is down, every Rails command prints
  "Connection refused" twice a second. The start command used to find its own name in the process
  list and conclude the exporter was already running.

  These scenarios run the real command in bash, with stand-ins for ss and RVM.

  Scenario Outline: Starting the exporter
    Given an app server where the exporter is "<before>" and "<launch>" when launched
    When the exporter start command runs
    Then it reports "<result>" and has launched the exporter <times> times

    Examples:
      | before | launch       | result      | times |
      | down   | comes up     | STARTED     | 1     |
      | up     | comes up     | ALREADY_UP  | 0     |
      | down   | cannot start | NOT_STARTED | 1     |
