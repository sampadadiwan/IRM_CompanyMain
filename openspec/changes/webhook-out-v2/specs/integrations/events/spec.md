# Spec Delta

## ADDED Requirements

### Requirement: Fund filter
A Slack, Teams or webhook connection SHALL be limitable to some of the firm's own funds; events of other funds SHALL NOT be sent.

### Requirement: Replay
A company admin SHALL be able to send the events of a date range (≤ 92 days, ≤ 500 events) again; a webhook replay SHALL keep the delivery id and carry X-CapHive-Replay: 1.

### Requirement: Message view
Each event entry in Activity SHALL show the message sent, never a signature or secret.
