# Cost review: Lakeview dev account

**Date:** YYYY-MM-DD **Reviewed by:** Jason Roland
**Question from the business:** what does the patient portal cost to run in dev, and how much can we cut without hurting it?

## 1. Where the money goes (before)

From `python3 scripts/cost-review.py` and Cost Explorer grouped by service.

| Service | Monthly (estimated) | Share |
| --- | --- | --- |
| | $ | % |
| **Total** | **$** | 100% |

**Biggest line:**

## 2. Findings

| # | Finding | Evidence | Monthly cost | Risk of changing it |
| --- | --- | --- | --- | --- |
| 1 | Dev runs production settings: a NAT gateway in each AZ and a Multi AZ database | `production_like = true` in aws-app-platform | $ | Dev loses AZ failover. Acceptable: nobody is harmed if dev is down for an hour |
| 2 | | | $ | |
| 3 | Waste found by the script | | $ | None |

## 3. Changes made

| Change | How | Monthly saving |
| --- | --- | --- |
| Dev uses one NAT gateway and a single AZ database | `production_like = false`, reviewed in `terraform plan`, applied through code | $ |
| | | $ |

## 4. Result (after)

| | Before | After | Saved |
| --- | --- | --- | --- |
| Estimated monthly | $ | $ | $ (__%) |

## 5. Guardrails so it stays fixed

- Dev account budget: email at 80% of $__ and when the month is forecast to go over (`infra/cost.tf`).
- Cost Anomaly Detection: daily summary for unusual spend by service.
- `terraform destroy` at the end of every lab session.

## 6. What I'd tell the manager

One or two sentences, in dollars: what it cost, what it costs now, what we gave up, and why that trade is right for dev but not for production.
