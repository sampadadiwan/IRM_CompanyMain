# Post-deploy steps — integration-portfolio-scale

None — migration `20261127110000_add_opened_at_to_integration_connect_links` adds a nullable `opened_at` column and
runs with the deploy; links sent before the release simply show "Link sent" until opened again. Copy a mapping and
bulk connect links use existing tables. No flag, credential, rake task or data fix. HubSpot and Dynamics read-back
was built as `crm-two-way-read-back`, which has its own file.
