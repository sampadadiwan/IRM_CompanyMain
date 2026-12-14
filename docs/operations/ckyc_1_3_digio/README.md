# CKYC 1.0 (Digio v1.3): source files

Files from Digio and CERSAI that [ckyc_1_3_setup.md](../ckyc_1_3_setup.md) relies on, kept as received (some
renamed for clarity; one SQL fix, noted below). Most came from links in Digio's guide. None holds a CapHive secret; the passwords and tokens
in them are Digio's placeholders and samples.

| File | What it is |
|---|---|
| `digio_digickyc_guide.md` | Digio's DigiCKYC v4 guide (API doc v1.3), exported as Markdown |
| `generating_keystore.md` | Digio's "Key Generation Guide": a self-signed key and certificate, then a `.jks` |
| `config-setup.sh` | Digio's setup script: writes the settings, keys and compose files; starts nothing |
| `v4_ckyc_properties.xlsx` | Digio's sheet explaining each setting, with example values, and server sizes |
| `cersai_user_manual_4.2.9_upload_public_key.pdf` | CERSAI's User Manual 1.12.3, section 4.2.9 (pages 41-42) |
| `Cersai_pub_uat.cer`, `Cersai_pub_prod.cer` | CERSAI's public certificate, from the sheet's "Example" columns. Both files are identical: `CN=DS CERSAI`, valid until 24 September 2027 |
| `axon_v4_migrations/` | Digio's "Axon V4 Migrations": the database SQL for v4.1.x. Run V1 to V9, `INDEXES.sql`, then the two `Validations/` files (setup guide, 4.2). **Changed from Digio's copy:** V1's 10 `ADD CONSTRAINT IF NOT EXISTS` lines, invalid in PostgreSQL, have the `IF NOT EXISTS` removed |

Kept here, not in `public/`, because `public/` is served by the app to anyone.
