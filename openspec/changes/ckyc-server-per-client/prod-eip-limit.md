# Production: raise the Elastic IP limit

- Every client gets their own server, and every server needs its own Elastic IP.
- AWS caps Elastic IPs per region. **Production looks full, so the next client's server probably can't be created.**
- This does not depend on the code in this change. **It can be done today.**

## Where we are (17 December 2026, Mumbai `ap-south-1`)

| Elastic IP | Used for | Release it? |
|---|---|---|
| `13.207.139.133` | Exponentia's CKYC + KRA server | **Never.** Whitelisted at CERSAI and CVL |
| `13.205.124.121` | Shared `CkycHost` | No. May be whitelisted |
| `13.200.80.155` | NAT gateway | No. The app's outbound internet |
| `13.126.139.146` | Attached, no name tag | No, not without finding out what it is |
| `52.66.35.233` | Attached, no name tag | No, not without finding out what it is |

- In use: **5**
- Limit EC2 reports for the account: **5**
- EC2's figure can be stale (staging shows 6 in use against a reported 5), so step 3 below checks the real one.

## Who can do it

- Someone with **admin access to the production AWS account** (`825199636520`).
- The `dev` IAM user can't: it is denied `servicequotas:*`.

## Steps (AWS console)

1. Sign in to the production account.
2. Switch the region to **Asia Pacific (Mumbai) ap-south-1**. The limit is per region.
3. Open **Service Quotas** > **AWS services** > **Amazon Elastic Compute Cloud (Amazon EC2)** > **EC2-VPC Elastic IPs**.
   Note the **Applied account-level quota value**.
4. Click **Request increase at account level**.
5. Enter **20** and submit. That leaves room for about 15 clients.
6. Watch **Service Quotas** > **Quota request history** until the status is **Approved**. Usually minutes to a couple of
   days; AWS may open a support case and ask what the addresses are for. An answer that works:

   > We run one outbound proxy per client. Indian regulatory registries (CERSAI and CVL KRA) accept API calls only from
   > an IP address each client has whitelisted, so every client needs a dedicated static IPv4 address.

## Same thing from the CLI

With admin credentials for the production account:

```sh
# what the limit is now
aws service-quotas get-service-quota --region ap-south-1 \
  --service-code ec2 --quota-code L-0263D0A3 --query 'Quota.Value'

# ask for 20
aws service-quotas request-service-quota-increase --region ap-south-1 \
  --service-code ec2 --quota-code L-0263D0A3 --desired-value 20
```

## Done when

- [ ] Applied value for **EC2-VPC Elastic IPs** in `ap-south-1` is 20 or more

## Notes

- Raising the limit is free. We pay only for addresses we actually create: about **₹335/month each**.
- **Staging** shows 6 in use against a reported 5. Check the same quota there before creating the test server for this change.
- Don't make room by releasing an address. A released address is normally gone for good, and if a client had
  whitelisted it they have to whitelist again.
