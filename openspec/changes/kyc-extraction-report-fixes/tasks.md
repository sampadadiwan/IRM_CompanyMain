# Tasks

## 1. XV stub document check

- [x] 1.1 In `KycDocExtractorAgent#store_extraction_results` XV stub path (L857-867), check if the rule's document is uploaded and visible before crediting it; use "Manual" when the document is missing
- [ ] 1.2 Verify on local: KYC with bank fields filled manually, no cancelled cheque uploaded → Save → tooltip shows Source = "Manual", XV status preserved
- [ ] 1.3 Verify on local: KYC with bank fields filled and cancelled cheque uploaded → Save → tooltip shows Source = "Cancelled Cheque"

## 2. Whole-change checks

- [ ] 2.1 `bundle exec rubocop app/packs/ai/support_agents/services/kyc_doc_extractor_agent.rb` clean
- [ ] 2.2 (user runs) `TEST_ENV_NUMBER=$RANDOM bundle exec cucumber features/kyc/kyc_doc_extractor_agent.feature features/kyc/kyc_doc_extractor_indicators.feature` green
