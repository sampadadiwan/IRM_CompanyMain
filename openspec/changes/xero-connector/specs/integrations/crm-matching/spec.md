# Spec Delta

## ADDED Requirements

### Requirement: Changed-after-approval items
The review list SHALL hold items for figures that changed in the other system after CapHive approved (or a person uploaded) them, showing the figure, the period and both values; Apply SHALL set the new value as unapproved and Dismiss SHALL keep the CapHive value.

#### Scenario: Apply
- **WHEN** an admin applies "Revenue · Oct 2026 · 12,40,000 → 12,90,000"
- **THEN** Oct revenue is 12,90,000, unapproved, and the item is Accepted

#### Scenario: Dismiss
- **WHEN** the admin dismisses it
- **THEN** Oct revenue stays 12,40,000 approved and the item returns only if Xero changes again
