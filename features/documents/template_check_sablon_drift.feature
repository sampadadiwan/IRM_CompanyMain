# Drift guard: the merge engine still behaves the way each Template Check rule says it does
# Worked examples: openspec/changes/add-sablon-template-check/business-rules.md#2-rules--phase-1
Feature: Template Check rules match the merge engine
  Renders each rule's fixture with Sablon itself. If a Sablon upgrade changes what happens to a field,
  a scenario here fails and the rule must be revisited.

# X4 — Error case: each rule's predicted effect, rendered by the engine for a non-individual investor
Scenario: Each rule's effect
  When the merge engine renders the template file "rule_1" for a non-individual investor
  Then the rendered document contains "INDIVIDUAL ONLY"
  When the merge engine renders the template file "rule_2" for a non-individual investor
  Then the rendered document contains "«investor_kyc.individual?:unless»"
  When the merge engine renders the template file "rule_3" for a non-individual investor
  Then the rendered document contains "«investor_kyc.PAN»"
  When the merge engine renders the template file "rule_4" for a non-individual investor
  Then the rendered document contains "«Qty_in_words»"
  When the merge engine renders the template file "rule_5" for a non-individual investor
  Then the rendered document contains "«=fund.name»"
  When the merge engine renders the template file "rule_6" for a non-individual investor
  Then the merge engine refuses to render it
  When the merge engine renders the template file "rule_7" for a non-individual investor
  Then the rendered document contains "«investor_kyc.individual?:endIf»"
  When the merge engine renders the template file "rule_8" for a non-individual investor
  Then the merge engine refuses to render it
  When the merge engine renders the template file "rule_9" for a non-individual investor
  Then the merge engine refuses to render it
  When the merge engine renders the template file "rule_10" for a non-individual investor
  Then the rendered document does not contain "Date:"
  When the merge engine renders the template file "clean" for a non-individual investor
  Then the rendered document contains "Dear partners,"
  # E62 — the :else of "investor_kyc.individual?" is not seen: for a false condition both branches are lost
  When the merge engine renders the template file "else_question" for a non-individual investor
  Then the rendered document does not contain "ELSE TEXT"
  And the rendered document contains "After"
  # E64 — "x:endif" is never the «x:endIf» the engine looks for: it refuses to render
  When the merge engine renders the template file "endif_lowercase" for a non-individual investor
  Then the merge engine refuses to render it

# E63 — Edge case: "=x:if" with no end is a value to the engine, so it renders (rule 6 is listed, but does not
# stop generation)
Scenario: Equals sign on a section with no end
  When the merge engine renders the template file "equals_no_end" for a non-individual investor
  Then the rendered document contains "STILL PRINTED"
