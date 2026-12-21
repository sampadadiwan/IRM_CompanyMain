# Exponentia: CKYC 1.0

Production entity 8022 "Xponentia Capital". Fund code `exponentia`. Set up with
`docs/operations/ckyc_1_3_setup.md` and `docs/operations/ckyc_direct_infra_setup.md`.

| File | What |
|---|---|
| `hosts.yml` | The fund's own CKYC host on each stack: instance, private IP (CapHive calls it), Elastic IP (CERSAI whitelists it), security group. Written by `bin/rails ckyc:host:create CLIENT=exponentia ENV_NAME=<stack>.in` |
| `exponentia_public_key.cer` | The fund's certificate, the public half of its keystore. The fund uploads it on CERSAI's portals. Public: safe to commit and email |
| `cersai_instructions.md` | What the fund does on CERSAI's portals, for us to send them |

**The private key is never in this folder.** The app uses the key saved, encrypted, on the fund's CKYC connection. The
keystore (`private_key.jks`) is also on the CKYC host in `/opt/ckyc-keys/exponentia/ckyc-keys/`, and the encrypted
backup is `config/ckyc_keys/<stack>.in/exponentia.yml.enc` (`bin/rails ckyc:keys:backup`). Its password is in SSM.
Setup: `docs/operations/ckyc_direct_infra_setup.md` and `docs/operations/ckyc_1_3_setup.md`.

CKYC and KRA both go through that host's tinyproxy; nothing else is needed on it.

When the certificate is renewed, replace `exponentia_public_key.cer` in the same commit as the new backup, so git
history shows which certificate CERSAI had at any time. The Elastic IPs are tagged `DoNotRelease`: releasing one
means the fund re-whitelists a new IP with CERSAI.
