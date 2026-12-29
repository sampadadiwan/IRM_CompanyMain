# Load test results, 29 December 2026

50 users for 10 minutes, on one local machine. One run each. The readable version is [load_test_rails_vs_irm_rs.html](../../load_test_rails_vs_irm_rs.html).

| File | Holds |
|---|---|
| `compare.md` | Server usage and every screen, side by side |
| `rails_only/`, `with_irm_rs/` | Each run's summary, screen timings, CPU and memory samples, job counts |

These runs came before the list order fix and before document generation was added to the test. The `with_irm_rs` run had 205 failed job attempts: MySQL reached its limit of 151 connections.
