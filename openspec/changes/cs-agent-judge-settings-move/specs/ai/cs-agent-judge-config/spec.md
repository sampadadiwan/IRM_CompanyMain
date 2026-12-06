# Spec Delta

## Purpose

Controls per-agent configuration of the LLM-as-Judge quality scorer for Customer Support Agent responses, allowing admins to enable/disable judging and select the judge model on each agent instance independently.

## ADDED Requirements

### Requirement: Judge settings stored per agent

The system SHALL store judge configuration (`judge_enabled`, `judge_model`) in the SupportAgent record's `json_fields` under a `judge_config` namespace, not in `EntitySetting`.

#### Scenario: Judge enabled on agent via json_fields
- **WHEN** an admin saves the CS Agent with "Enable LLM-as-Judge" checked and judge model set to "gpt-4o"
- **THEN** the agent's `json_fields["judge_config"]` SHALL contain `{"enabled": true, "model": "gpt-4o"}`

#### Scenario: Judge disabled on agent via json_fields
- **WHEN** an admin saves the CS Agent with "Enable LLM-as-Judge" unchecked
- **THEN** the agent's `json_fields["judge_config"]["enabled"]` SHALL be `false`

### Requirement: Per-agent judge independence

The system SHALL allow each CustomerSupportAgent instance to have independent judge settings. Changing the judge configuration on one CS Agent instance SHALL NOT affect any other CS Agent instance, even within the same entity.

#### Scenario: Two CS Agents with different judge settings
- **WHEN** entity has CS Agent A with judge enabled and CS Agent B with judge disabled
- **THEN** responses from Agent A SHALL be scored by the judge
- **THEN** responses from Agent B SHALL NOT be scored by the judge

### Requirement: Judge config UI on agent edit page

The system SHALL render a "Response Quality Judge" config section on the CS Agent edit page, containing an "Enable LLM-as-Judge" checkbox and a "Judge Model" select dropdown. This section SHALL appear only for agents with `agent_type == "CustomerSupportAgent"`.

#### Scenario: CS Agent edit page shows judge config
- **WHEN** an admin opens the edit page for a CustomerSupportAgent
- **THEN** a "Response Quality Judge" section SHALL appear below the AI Model field
- **THEN** the section SHALL contain the enable toggle and model dropdown

#### Scenario: Non-CS agent edit page does not show judge config
- **WHEN** an admin opens the edit page for a KycDocExtractorAgent
- **THEN** no "Response Quality Judge" section SHALL appear

### Requirement: Judge config removed from entity page

The system SHALL NOT display the "CS Agent — Response Quality Judge" section on the Entity edit page or the "CS Agent Judge" row on the Entity show page.

#### Scenario: Entity edit page has no judge section
- **WHEN** an admin opens the Entity edit page
- **THEN** no "CS Agent — Response Quality Judge" section SHALL appear

#### Scenario: Entity show page has no judge row
- **WHEN** an admin views the Entity show page
- **THEN** no "CS Agent Judge" row SHALL appear

### Requirement: ResponseJudgeJob reads agent-level config

The `ResponseJudgeJob` SHALL read judge enablement and model from the SupportAgent record that produced the response, not from EntitySetting.

#### Scenario: Judge job uses agent-level settings
- **WHEN** a CS Agent with judge enabled and model "gpt-4o" produces a response
- **THEN** the ResponseJudgeJob SHALL check `support_agent.judge_enabled?`
- **THEN** the ResponseJudgeJob SHALL use the model from `support_agent.judge_model_name`

#### Scenario: Judge job skips when agent judge is disabled
- **WHEN** a CS Agent with judge disabled produces a response
- **THEN** no ResponseJudgeJob SHALL be enqueued

### Requirement: Judge model fallback chain

When no explicit judge model is set on the agent, the system SHALL resolve the model using this fallback chain: agent's `judge_model` → `ENV["CS_JUDGE_MODEL"]` → agent's own `llm_model` → `ENV["DEFAULT_MODEL"]` → `"gpt-4o-mini"`.

#### Scenario: Fallback to agent's own LLM model
- **WHEN** a CS Agent has no explicit judge model but has `llm_model` set to "claude-haiku-4.5"
- **THEN** the judge SHALL use "claude-haiku-4.5" for scoring

#### Scenario: Fallback to default when no model set anywhere
- **WHEN** a CS Agent has no explicit judge model and no `llm_model`
- **THEN** the judge SHALL use `ENV["DEFAULT_MODEL"]` or "gpt-4o-mini"

### Requirement: Data migration preserves existing settings

A data migration SHALL copy each entity's existing `cs_judge_enabled` and `cs_judge_model` from EntitySetting into the `json_fields["judge_config"]` of every CustomerSupportAgent belonging to that entity.

#### Scenario: Migration copies entity settings to agent
- **WHEN** the migration runs and entity has `cs_judge_enabled: true, cs_judge_model: "gpt-4o"` with one CS Agent
- **THEN** the CS Agent's `json_fields["judge_config"]` SHALL be `{"enabled": true, "model": "gpt-4o"}`

#### Scenario: Migration handles entity with multiple CS Agents
- **WHEN** the migration runs and entity has two CS Agents
- **THEN** both agents SHALL receive the entity's judge settings in their `json_fields`

#### Scenario: Migration handles entity with no CS Agent
- **WHEN** the migration runs and entity has no CustomerSupportAgent
- **THEN** no error SHALL occur and no data SHALL be written

### Requirement: Entity-level judge columns dropped

After the data migration copies values, the `cs_judge_enabled` and `cs_judge_model` columns SHALL be dropped from the `entity_settings` table. The `cs_judge_enabled?` and `cs_judge_model_name` methods SHALL be removed from the `EntitySetting` model.

#### Scenario: Columns no longer exist after migration
- **WHEN** both migrations have run
- **THEN** the `entity_settings` table SHALL NOT have `cs_judge_enabled` or `cs_judge_model` columns
- **THEN** the `EntitySetting` model SHALL NOT respond to `cs_judge_enabled?` or `cs_judge_model_name`
