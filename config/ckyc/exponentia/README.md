# Exponentia: CKYC 1.0

Production entity 8022 "Xponentia Capital". Fund code `exponentia`. Set up with
`docs/operations/ckyc_1_3_setup.md`.

| File | What |
|---|---|
| `hosts.yml` | The fund's own CKYC host on each stack: instance, private IP (CapHive calls it), Elastic IP (CERSAI whitelists it), security group. Written by `bin/rails ckyc:host:create CLIENT=exponentia ENV_NAME=<stack>.in` |
| `exponentia_public_key.cer` | The fund's certificate, the public half of its keystore (setup doc, 2.3). The fund uploads it on CERSAI's portals. Public: safe to commit and email |
| `cersai_instructions.md` | What the fund does on CERSAI's portals, for us to send them |

**The private key is never in this folder.** The keystore (`private_key.jks`) lives on the CKYC host in
`/opt/ckyc/exponentia/api-server/ckyc-keys/`; its only other copy is the encrypted backup
`config/ckyc_keys/<stack>.in/exponentia.yml.enc` (`bin/rails ckyc:keys:backup`). Its password is in SSM.

| Round | Stack | Service | Port | UI port | CERSAI |
|---|---|---|---|---|---|
| 1 | staging | `exponentia_uat` | 1432 | 4232 | Testbed |
| 2 | staging | `exponentia` | 1433 | 4233 | Live |
| 3 | production | `exponentia` | 1431 | 4231 | Live |

When the certificate is renewed, replace `exponentia_public_key.cer` in the same commit as the new backup, so git
history shows which certificate CERSAI had at any time. The Elastic IPs are tagged `DoNotRelease`: releasing one
means the fund re-whitelists a new IP with CERSAI.
