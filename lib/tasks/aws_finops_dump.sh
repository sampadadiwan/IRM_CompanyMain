#!/usr/bin/env bash
# aws_finops_dump.sh — READ-ONLY dump of AWS cost + resource data for FinOps analysis.
#
# Normally run via:  bundle exec rake "aws:finops_dump[production.in]"
# (aws:environment loads that env's AWS keys into ENV, then this script runs.)
#
# Only calls describe/list/get APIs. Never creates, modifies or deletes anything.
# Cost Explorer calls cost ~$0.01 each (~30 per run, ~$0.30).
#
# Usage:
#   lib/tasks/aws_finops_dump.sh [-p PROFILE] [-o OUTDIR] [-r "region1 region2"] [-m MONTHS]
#
#   -p  AWS profile (default: standard credential chain — env keys, $AWS_PROFILE, ...)
#   -o  output root (default: ./finops-dumps); each run writes OUTDIR/<account>/<UTC timestamp>/
#   -r  regions to scan (default: all regions enabled in the account)
#   -m  months of Cost Explorer history (default: 12)
#
# Cron (1st of every month, 06:00):
#   0 6 1 * * cd /path/to/IRM && bundle exec rake "aws:finops_dump[production.in]" >> log/finops_dump.log 2>&1
#
# Recommended IAM: AWS-managed "ReadOnlyAccess" (includes ce:Get*, compute-optimizer:Get*).

set -uo pipefail

PROFILE="${AWS_PROFILE:-}"
OUTROOT="./finops-dumps"
REGIONS=""
MONTHS=12

while getopts "p:o:r:m:h" opt; do
  case $opt in
    p) PROFILE=$OPTARG ;;
    o) OUTROOT=$OPTARG ;;
    r) REGIONS=$OPTARG ;;
    m) MONTHS=$OPTARG ;;
    *) sed -n '2,20p' "$0"; exit 1 ;;
  esac
done

# Only pin a profile when asked: a stray AWS_PROFILE would override the static keys
# that aws:environment exports for the rake task.
if [[ -n "$PROFILE" ]]; then export AWS_PROFILE="$PROFILE"; else unset AWS_PROFILE; fi
export AWS_PAGER="" AWS_RETRY_MODE=adaptive AWS_MAX_ATTEMPTS=8
command -v aws >/dev/null || { echo "aws cli not found"; exit 1; }
command -v jq  >/dev/null || { echo "jq not found"; exit 1; }

# One dump at a time: a second concurrent run (e.g. a rake task re-run in another
# terminal) interleaves output and doubles API load. flock frees the lock on exit/kill.
mkdir -p "$OUTROOT"
exec 9>"$OUTROOT/.lock"
flock -n 9 || { echo "Another aws_finops_dump run is already writing to $OUTROOT — aborting."; exit 1; }

IDENTITY=$(aws sts get-caller-identity --output json) || { echo "AWS credentials are invalid (profile: ${PROFILE:-<env/default chain>})"; exit 1; }
ACCOUNT=$(jq -r .Account <<<"$IDENTITY")
TS=$(date -u +%Y%m%dT%H%M%SZ)
OUT="$OUTROOT/$ACCOUNT/$TS"
mkdir -p "$OUT"/{cost,global,regions}
echo "$IDENTITY" > "$OUT/identity.json"
ERRLOG="$OUT/errors.log"; : > "$ERRLOG"

log() { echo "[$(date -u +%H:%M:%S)] $*"; }

# run FILE aws-args...  -> writes JSON to FILE. Never aborts the dump:
#   - NoSuch* (e.g. bucket has no lifecycle rules) is an answer, not a failure: saved as {"_none": code}
#   - a crash inside the CLI itself (Python traceback, seen under load) is retried once
#   - anything else (AccessDenied, ...) is logged to errors.log
run() {
  local file=$1; shift
  local attempt err
  for attempt in 1 2; do
    if aws "$@" --output json > "$file" 2>"$ERRLOG.tmp"; then rm -f "$ERRLOG.tmp"; return; fi
    err=$(cat "$ERRLOG.tmp")
    if [[ $err =~ \((NoSuch[A-Za-z]+)\) ]]; then
      jq -n --arg c "${BASH_REMATCH[1]}" '{_none:$c}' > "$file"; rm -f "$ERRLOG.tmp"; return
    fi
    [[ $err == *Traceback* && $attempt == 1 ]] || break
    sleep 2
  done
  { echo "--- FAILED: aws $*"; echo "$err"; } >> "$ERRLOG"
  rm -f "$file" "$ERRLOG.tmp"
}

# ---------- Dates ----------
TODAY=$(date -u +%Y-%m-%d)
MONTH_START=$(date -u +%Y-%m-01)
HIST_START=$(date -u -d "$MONTH_START -$MONTHS months" +%Y-%m-%d)
LAST_MONTH_START=$(date -u -d "$MONTH_START -1 month" +%Y-%m-%d)
D30=$(date -u -d "$TODAY -30 days" +%Y-%m-%d)
D90=$(date -u -d "$TODAY -90 days" +%Y-%m-%d)
CE="--region us-east-1"

# ---------- Cost Explorer ----------
log "Cost Explorer: $HIST_START .. $TODAY"
M="--time-period Start=$HIST_START,End=$TODAY --granularity MONTHLY --metrics UnblendedCost AmortizedCost UsageQuantity"
run "$OUT/cost/monthly_total.json"          ce get-cost-and-usage $CE $M
run "$OUT/cost/monthly_by_service.json"     ce get-cost-and-usage $CE $M --group-by Type=DIMENSION,Key=SERVICE
run "$OUT/cost/monthly_by_region.json"      ce get-cost-and-usage $CE $M --group-by Type=DIMENSION,Key=REGION
run "$OUT/cost/monthly_by_account.json"     ce get-cost-and-usage $CE $M --group-by Type=DIMENSION,Key=LINKED_ACCOUNT
run "$OUT/cost/monthly_by_purchase_type.json" ce get-cost-and-usage $CE $M --group-by Type=DIMENSION,Key=PURCHASE_TYPE
run "$OUT/cost/monthly_by_record_type.json" ce get-cost-and-usage $CE $M --group-by Type=DIMENSION,Key=RECORD_TYPE
run "$OUT/cost/daily_by_service_30d.json"   ce get-cost-and-usage $CE --time-period Start=$D30,End=$TODAY --granularity DAILY --metrics UnblendedCost --group-by Type=DIMENSION,Key=SERVICE
L="--time-period Start=$LAST_MONTH_START,End=$MONTH_START --granularity MONTHLY --metrics UnblendedCost UsageQuantity"
run "$OUT/cost/last_month_by_service_usage_type.json" ce get-cost-and-usage $CE $L --group-by Type=DIMENSION,Key=SERVICE Type=DIMENSION,Key=USAGE_TYPE
run "$OUT/cost/last_month_by_instance_type.json"      ce get-cost-and-usage $CE $L --group-by Type=DIMENSION,Key=INSTANCE_TYPE Type=DIMENSION,Key=REGION
run "$OUT/cost/last_month_by_operation.json"          ce get-cost-and-usage $CE $L --group-by Type=DIMENSION,Key=SERVICE Type=DIMENSION,Key=OPERATION
run "$OUT/cost/cost_allocation_tags.json"   ce list-cost-allocation-tags $CE --status Active
# Spend by each active cost-allocation tag (shows untagged share)
if [[ -f "$OUT/cost/cost_allocation_tags.json" ]]; then
  for tag in $(jq -r '.CostAllocationTags[]?.TagKey' "$OUT/cost/cost_allocation_tags.json" | head -10); do
    safe=$(tr -c 'A-Za-z0-9_-' '_' <<<"$tag")
    run "$OUT/cost/last_month_by_tag_$safe.json" ce get-cost-and-usage $CE $L --group-by Type=TAG,Key="$tag"
  done
fi
# Commitments
run "$OUT/cost/sp_coverage.json"        ce get-savings-plans-coverage $CE --time-period Start=$D90,End=$TODAY --granularity MONTHLY
run "$OUT/cost/sp_utilization.json"     ce get-savings-plans-utilization $CE --time-period Start=$D90,End=$TODAY --granularity MONTHLY
run "$OUT/cost/ri_coverage.json"        ce get-reservation-coverage $CE --time-period Start=$D90,End=$TODAY --granularity MONTHLY
run "$OUT/cost/ri_utilization.json"     ce get-reservation-utilization $CE --time-period Start=$D90,End=$TODAY --granularity MONTHLY
for sp in COMPUTE_SP EC2_INSTANCE_SP; do
  run "$OUT/cost/sp_reco_${sp}.json" ce get-savings-plans-purchase-recommendation $CE \
    --savings-plans-type $sp --term-in-years ONE_YEAR --payment-option NO_UPFRONT --lookback-period-in-days THIRTY_DAYS
done
for svc in "Amazon Elastic Compute Cloud - Compute" "Amazon Relational Database Service" "Amazon ElastiCache" "Amazon OpenSearch Service"; do
  safe=$(tr -c 'A-Za-z0-9' '_' <<<"$svc")
  run "$OUT/cost/ri_reco_$safe.json" ce get-reservation-purchase-recommendation $CE --service "$svc" \
    --term-in-years ONE_YEAR --payment-option NO_UPFRONT --lookback-period-in-days THIRTY_DAYS
done
run "$OUT/cost/rightsizing_reco.json" ce get-rightsizing-recommendation $CE --service AmazonEC2 \
  --configuration RecommendationTarget=SAME_INSTANCE_FAMILY,BenefitsConsidered=true
run "$OUT/cost/anomalies_90d.json"    ce get-anomalies $CE --date-interval StartDate=$D90,EndDate=$TODAY
run "$OUT/cost/forecast.json"         ce get-cost-forecast $CE --time-period Start=$TODAY,End=$(date -u -d "$MONTH_START +2 months" +%Y-%m-%d) --metric UNBLENDED_COST --granularity MONTHLY

# ---------- Global ----------
log "Global resources"
run "$OUT/global/budgets.json"          budgets describe-budgets --account-id "$ACCOUNT"
run "$OUT/global/s3_buckets.json"       s3api list-buckets
run "$OUT/global/cloudfront.json"       cloudfront list-distributions
run "$OUT/global/route53_zones.json"    route53 list-hosted-zones
run "$OUT/global/savings_plans.json"    savingsplans describe-savings-plans $CE
run "$OUT/global/compute_optimizer_status.json" compute-optimizer get-enrollment-status $CE

if [[ -f "$OUT/global/s3_buckets.json" ]]; then
  mkdir -p "$OUT/global/s3"
  for b in $(jq -r '.Buckets[].Name' "$OUT/global/s3_buckets.json"); do
    loc=$(aws s3api get-bucket-location --bucket "$b" --query LocationConstraint --output text 2>/dev/null)
    [[ -z "$loc" || "$loc" == "None" ]] && loc=us-east-1
    d="$OUT/global/s3/$b"; mkdir -p "$d"; echo "$loc" > "$d/region.txt"
    run "$d/lifecycle.json"         s3api get-bucket-lifecycle-configuration --bucket "$b" --region "$loc"
    run "$d/versioning.json"        s3api get-bucket-versioning --bucket "$b" --region "$loc"
    run "$d/intelligent_tiering.json" s3api list-bucket-intelligent-tiering-configurations --bucket "$b" --region "$loc"
    run "$d/multipart_uploads.json" s3api list-multipart-uploads --bucket "$b" --region "$loc" --max-uploads 100
    # Size + object count by storage class (daily metric, free)
    run "$d/size_metrics.json" cloudwatch get-metric-data --region "$loc" \
      --start-time "$(date -u -d '-3 days' +%FT%TZ)" --end-time "$(date -u +%FT%TZ)" \
      --metric-data-queries "$(jq -nc --arg b "$b" '
        [ "StandardStorage","StandardIAStorage","OneZoneIAStorage","IntelligentTieringFAStorage",
          "IntelligentTieringIAStorage","GlacierStorage","GlacierInstantRetrievalStorage","DeepArchiveStorage" ]
        | to_entries | map({Id:("s\(.key)"),Label:.value,
            MetricStat:{Metric:{Namespace:"AWS/S3",MetricName:"BucketSizeBytes",
              Dimensions:[{Name:"BucketName",Value:$b},{Name:"StorageType",Value:.value}]},Period:86400,Stat:"Average"}})
        + [{Id:"objs",Label:"NumberOfObjects",MetricStat:{Metric:{Namespace:"AWS/S3",MetricName:"NumberOfObjects",
              Dimensions:[{Name:"BucketName",Value:$b},{Name:"StorageType",Value:"AllStorageTypes"}]},Period:86400,Stat:"Average"}}]')"
  done
fi

# ---------- Regional ----------
if [[ -z "$REGIONS" ]]; then
  REGIONS=$(aws ec2 describe-regions --region us-east-1 --query 'Regions[].RegionName' --output text)
fi
END=$(date -u +%FT%TZ); START14=$(date -u -d '-14 days' +%FT%TZ)

# cpu_metrics REGION NAMESPACE DIMNAME IDS... -> 14-day hourly avg+max CPU per resource
cpu_metrics() {
  local r=$1 ns=$2 dim=$3 file=$4; shift 4
  [[ $# -eq 0 ]] && return
  local q; q=$(printf '%s\n' "$@" | jq -R . | jq -sc --arg ns "$ns" --arg dim "$dim" '
    to_entries | map(
      {Id:("a\(.key)"),Label:("\(.value)|avg"),MetricStat:{Metric:{Namespace:$ns,MetricName:"CPUUtilization",Dimensions:[{Name:$dim,Value:.value}]},Period:3600,Stat:"Average"}},
      {Id:("m\(.key)"),Label:("\(.value)|max"),MetricStat:{Metric:{Namespace:$ns,MetricName:"CPUUtilization",Dimensions:[{Name:$dim,Value:.value}]},Period:3600,Stat:"Maximum"}}
    ) | .[:500]')
  run "$file" cloudwatch get-metric-data --region "$r" --start-time "$START14" --end-time "$END" --metric-data-queries "$q"
}

for r in $REGIONS; do
  log "Region $r"
  d="$OUT/regions/$r"; mkdir -p "$d"
  R="--region $r"
  run "$d/ec2_instances.json"     ec2 describe-instances $R
  run "$d/ebs_volumes.json"       ec2 describe-volumes $R
  run "$d/ebs_snapshots.json"     ec2 describe-snapshots $R --owner-ids self
  run "$d/amis.json"              ec2 describe-images $R --owners self
  run "$d/eips.json"              ec2 describe-addresses $R
  run "$d/nat_gateways.json"      ec2 describe-nat-gateways $R
  run "$d/vpc_endpoints.json"     ec2 describe-vpc-endpoints $R
  run "$d/reserved_instances.json" ec2 describe-reserved-instances $R
  run "$d/elbv2.json"             elbv2 describe-load-balancers $R
  run "$d/elbv2_target_groups.json" elbv2 describe-target-groups $R
  run "$d/elb_classic.json"       elb describe-load-balancers $R
  run "$d/rds_instances.json"     rds describe-db-instances $R
  run "$d/rds_clusters.json"      rds describe-db-clusters $R
  run "$d/rds_snapshots.json"     rds describe-db-snapshots $R --snapshot-type manual
  run "$d/elasticache.json"       elasticache describe-cache-clusters $R
  run "$d/opensearch.json"        opensearch list-domain-names $R
  run "$d/dynamodb_tables.json"   dynamodb list-tables $R
  run "$d/lambda.json"            lambda list-functions $R
  run "$d/ecs_clusters.json"      ecs list-clusters $R
  run "$d/eks_clusters.json"      eks list-clusters $R
  run "$d/log_groups.json"        logs describe-log-groups $R
  run "$d/ecr_repos.json"         ecr describe-repositories $R
  run "$d/kms_keys.json"          kms list-keys $R
  run "$d/secrets.json"           secretsmanager list-secrets $R
  run "$d/cw_alarms.json"         cloudwatch describe-alarms $R

  # Drop empty regional files so the dump stays readable
  for f in "$d"/*.json; do
    [[ -f "$f" ]] && jq -e '[.. | arrays | select(length>0)] | length == 0' "$f" >/dev/null 2>&1 && rm -f "$f"
  done

  # Utilization (14d hourly) for running EC2 + RDS
  if [[ -f "$d/ec2_instances.json" ]]; then
    mapfile -t ids < <(jq -r '.Reservations[].Instances[] | select(.State.Name=="running") | .InstanceId' "$d/ec2_instances.json")
    cpu_metrics "$r" AWS/EC2 InstanceId "$d/ec2_cpu_14d.json" "${ids[@]}"
    [[ ${#ids[@]} -gt 0 ]] && run "$d/compute_optimizer_ec2.json" compute-optimizer get-ec2-instance-recommendations $R
  fi
  if [[ -f "$d/rds_instances.json" ]]; then
    mapfile -t ids < <(jq -r '.DBInstances[].DBInstanceIdentifier' "$d/rds_instances.json")
    cpu_metrics "$r" AWS/RDS DBInstanceIdentifier "$d/rds_cpu_14d.json" "${ids[@]}"
  fi
  if [[ -f "$d/nat_gateways.json" ]]; then
    mapfile -t ids < <(jq -r '.NatGateways[] | select(.State=="available") | .NatGatewayId' "$d/nat_gateways.json")
    if [[ ${#ids[@]} -gt 0 ]]; then
      q=$(printf '%s\n' "${ids[@]}" | jq -R . | jq -sc 'to_entries | map({Id:("n\(.key)"),Label:.value,
          MetricStat:{Metric:{Namespace:"AWS/NATGateway",MetricName:"BytesOutToDestination",Dimensions:[{Name:"NatGatewayId",Value:.value}]},Period:86400,Stat:"Sum"}})')
      run "$d/nat_bytes_14d.json" cloudwatch get-metric-data $R --start-time "$START14" --end-time "$END" --metric-data-queries "$q"
    fi
  fi
  rmdir "$d" 2>/dev/null || true   # region had nothing
done

# ---------- Manifest ----------
jq -n --arg account "$ACCOUNT" --arg ts "$TS" --arg profile "${PROFILE:-env}" --arg env_name "${FINOPS_ENV_NAME:-}" --arg regions "$REGIONS" \
  --argjson months "$MONTHS" --arg arn "$(jq -r .Arn <<<"$IDENTITY")" \
  '{account:$account, caller:$arn, env_name:$env_name, profile:$profile, collected_at:$ts, months:$months, regions:($regions|split(" ")|map(select(length>0)))}' \
  > "$OUT/manifest.json"
ln -sfn "$TS" "$OUTROOT/$ACCOUNT/latest"

fails=$(grep -c '^--- FAILED' "$ERRLOG" || true)
log "Done -> $OUT  ($(find "$OUT" -name '*.json' | wc -l) files, $fails failed calls; see errors.log)"
