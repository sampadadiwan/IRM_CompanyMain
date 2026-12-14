@whatsapp_response_formatting @ai @notification
Feature: AI assistant tables are readable on WhatsApp
  As an investor chatting with the LP assistant on WhatsApp
  I want tables in its answers laid out as one card per row
  So that I can read them on a phone, where WhatsApp cannot render Markdown tables

  # 2026-11-12: "Show me my funds" came back with the raw table text, "Fund | IRR (XIRR) | As of"
  # and a "---|---|---" separator. The model had written the table without outer pipes, which the
  # formatter did not recognise. A monospace table was tried and wrapped on a phone, so each row
  # is now a card: the first column in bold, then "Header: value" lines.

  Scenario: A Markdown table without outer pipes becomes one card per row
    When the assistant's answer is formatted for WhatsApp:
      """
      Here are the current IRR figures across your funds:

      Fund | IRR (XIRR) | As of
      ---|---|---
      Fund 1 (INR) | 21.06% | 29 May 2026
      Growth Fund (USD) | -27.98% | 29 May 2026

      Let me know if you'd like more.
      """
    Then the WhatsApp message should be:
      """
      Here are the current IRR figures across your funds:

      *Fund 1 (INR)*
      IRR (XIRR): 21.06%
      As of: 29 May 2026

      *Growth Fund (USD)*
      IRR (XIRR): -27.98%
      As of: 29 May 2026

      Let me know if you'd like more.
      """

  Scenario: A Markdown table with outer pipes, a bold name and an empty cell
    When the assistant's answer is formatted for WhatsApp:
      """
      | Fund | IRR | As of |
      |:-----|----:|:-----:|
      | **New Test Fund** | N/A | |
      """
    Then the WhatsApp message should be:
      """
      *New Test Fund*
      IRR: N/A
      """

  Scenario: An HTML table uses the same layout
    When the assistant's answer is formatted for WhatsApp:
      """
      <table><tr><th>Fund</th><th>Commitment</th></tr><tr><td>One</td><td>₹10,00,000</td></tr></table>
      """
    Then the WhatsApp message should be:
      """
      *One*
      Commitment: ₹10,00,000
      """

  Scenario: A horizontal rule and a sentence with a pipe are left alone
    When the assistant's answer is formatted for WhatsApp:
      """
      Summary   |   details below

      ---

      Done.
      """
    Then the WhatsApp message should be:
      """
      Summary | details below

      ---

      Done.
      """

  Scenario: A "#" column is not turned into a heading, and links in cells are converted
    When the assistant's answer is formatted for WhatsApp:
      """
      Fund | # of LPs | Fact sheet
      ---|---|---
      **One** | 12 | [PDF](https://example.com/one.pdf)

      ## Next steps
      """
    Then the WhatsApp message should be:
      """
      *One*
      # of LPs: 12
      Fact sheet: PDF: https://example.com/one.pdf

      *Next steps*
      """

  # W9 (whatsapp-assistant-flow) — WhatsApp shows "- " literally and a "* " line start reads like a stray
  # bold marker, so list items become "•" bullets, nested ones "◦" behind an em space; a "---" rule and a
  # "*bold*" line start are left alone
  Scenario: List items become bullets
    When the assistant's answer is formatted for WhatsApp:
      """
      Your commitment in *Macro Fund* is *$1,000,000*.

      - **Called:** $550,000
        - Paid: $530,000
      * Uncalled: $450,000
      ---
      *Next call* is due Aug 19, 2026.
      """
    Then the WhatsApp message should be:
      """
      Your commitment in *Macro Fund* is *$1,000,000*.

      • *Called:* $550,000
       ◦ Paid: $530,000
      • Uncalled: $450,000
      ---
      *Next call* is due Aug 19, 2026.
      """
