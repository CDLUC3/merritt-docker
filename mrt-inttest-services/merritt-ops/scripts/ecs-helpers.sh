#! /bin/bash

service_ip() {
  local service=$1
  local result=$(aws servicediscovery discover-instances \
    --service-name "$service" --namespace-name "merritt-${MERRITT_ECS}")
  
  local count=$(echo "$result" | jq '.Instances | length')
  
  if [ "$count" -eq 0 ]; then
    echo "no-host-found-for-$service"
    return
  fi
  
  echo "$result" | jq -r ".Instances[ $RANDOM % $count ].Attributes.AWS_INSTANCE_IPV4"
}

all_service_ips() {
  local service=$1
  local endpoint=$2
  local ips=$(aws servicediscovery discover-instances \
    --service-name "$service" --namespace-name "merritt-${MERRITT_ECS}" \
    | jq -r '.Instances[].Attributes.AWS_INSTANCE_IPV4')
  for ip in $ips
  do
    echo "http://${ip}:8080/${service}/${endpoint}"
    curl -X POST --no-progress-meter "http://${ip}:8080/${service}/${endpoint}"
  done
}

admintool_ip() {
  service_ip admintool
}

admintool_base() {
  echo "http://$(admintool_ip):9292"
}

ingest_base() {
  host=$(service_ip ingest):8080/ingest
  echo ${SVC_INGEST:-$host}
}

store_base() {
  host=$(service_ip store):8080/store
  echo ${SVC_STORE:-$host}
}

access_base() {
  host=$(service_ip access):8080/store
  echo ${SVC_ACCESS:-$host}
}

audit_base() {
  host=$(service_ip audit):8080/audit
  echo ${SVC_AUDIT:-$host}
}

replic_base() {
  host=$(service_ip replic):8080/replic
  echo ${SVC_REPLIC:-$host}
}

inventory_base() {
  host=$(service_ip inventory):8080/inventory
  echo ${SVC_INVENTORY:-$host}
}

ui_base() {
  host=$(service_ip ui):8086
  echo ${SVC_UI:-$host}
}

curl_format() {
  echo "Status: %{http_code}; Size: %{size_download}; Time: %{time_total}"
}

test_route() {
  route=$1
  status=$(curl -H "Accept: application/json" -o /tmp/curl.json -s -w "$(curl_format)" $(admintool_base)${route}) || return
  title=$(cat /tmp/curl.json | jq -r '.context.title // "na"' 2>/dev/null)
  rows=$(cat /tmp/curl.json | jq -r '(.table | length | tostring)' 2>/dev/null)
  result=$(cat /tmp/curl.json | jq -r '((.status // "NA") + ": " + .status_message)' 2>/dev/null)

  echo "Result: $result; Rows: $rows; $status; Title: $title; Route: $route"

  # Extract numeric HTTP status code from curl -w output (e.g., "Status: 200; ...")
  code=$(echo "$status" | sed -nE 's/.*Status: ([0-9]{3}).*/\1/p')

  # Note that is it valid for a test to "FAIL"
  # On the other hand, "ERROR" indicates a software or enviornment bug
  if [ "${code:-0}" -ge 400 ] || [[ "$result" == "ERROR"* ]]
  then
    return 1
  fi
}


post_route() {
  route=$1
  status=$(curl -X POST -H "Accept: application/json" -o /tmp/curl.json -s -w "$(curl_format)" $(admintool_base)${route}) || return
  title=$(cat /tmp/curl.json | jq -r '.context.title // "na"' 2>/dev/null)
  rows=$(cat /tmp/curl.json | jq -r '(.table | length | tostring)' 2>/dev/null)
  result=$(cat /tmp/curl.json | jq -r '((.status // "NA") + ": " + .status_message)' 2>/dev/null)

  echo "Result: $result; Rows: $rows; $status; Title: $title; Route: $route"

  # Extract numeric HTTP status code from curl -w output (e.g., "Status: 200; ...")
  code=$(echo "$status" | sed -nE 's/.*Status: ([0-9]{3}).*/\1/p')

  if [ "${code:-0}" -ge 400 ] || [[ "$result" == "ERROR"* ]]
  then
    return 1
  fi
}

admintool_test_routes() {
  stat=0
  for route in $(curl --no-progress-meter "$(admintool_base)/test/routes" | jq -r '.[]')
  do
    test_route $route || stat=1
  done
  return $stat
}

admintool_run_consistency_checks() {
  post_route '/queries/update-billing' || return 1
  for route in $(curl --no-progress-meter "$(admintool_base)/test/consistency" | jq -r '.[]')
  do
    test_route $route || return
  done
}

zk_snapshot() {
  
  echo "POST $(admintool_base)/ops/zk/snapshot... then wait 30 sec"
  curl --no-progress-meter -X POST $(admintool_base)/ops/zk/snapshot
}

zk_restore() {
  echo "POST $(admintool_base)/ops/zk/restore"
  curl --no-progress-meter -X POST $(admintool_base)/ops/zk/restore
}

service_retag_redeploy() {
  service=$1
  escalope_add_block $service 12 "service_retag_redeploy" ""
  echo "POST $(admintool_base)/infra/retag-redeploy/${service}"
  curl --no-progress-meter -X POST $(admintool_base)/infra/ecs/retag-redeploy/${service}
}

service_retag_deploy() {
  service=$1
  count=$2
  escalope_add_block $service 12 "service_retag_deploy" ""
  echo "POST $(admintool_base)/infra/retag-deploy/${service}?count=${count}"
  curl --no-progress-meter -X POST $(admintool_base)/infra/ecs/retag-deploy/${service}?count=${count}
}

service_redeploy() {
  service=$1
  # on a simple redeployment, escalope should not get triggered for highly available services
  # https://github.com/CDLUC3/mrt-doc/issues/2905
  # escalope_add_block $service 12 "service_redeploy" ""
  echo "POST $(admintool_base)/infra/redeploy/${service}"
  curl --no-progress-meter -X POST $(admintool_base)/infra/ecs/redeploy/${service}
}

pause_ingest() {
  echo "POST $(admintool_base)/ops/zk/ingest/pause"
  curl --no-progress-meter -X POST $(admintool_base)/ops/zk/ingest/pause
}

unpause_ingest() {
  echo "POST $(admintool_base)/ops/zk/ingest/unpause"
  curl --no-progress-meter -X POST $(admintool_base)/ops/zk/ingest/unpause
}

launch_end2end_tests() {
  echo "POST $(admintool_base)/infra/ecs/tasks/launch/mrt-integ-tests/runEndToEndTests"
  curl --no-progress-meter -X POST $(admintool_base)/infra/ecs/tasks/launch/mrt-integ-tests/runEndToEndTests
}

stack_init() {
  echo "POST $(admintool_base)/stack-init"
  curl --no-progress-meter -X POST $(admintool_base)/stack-init
}

make_status() {
  datetime=$(TZ="America/Los_Angeles" date "+%Y-%m-%d %H:%M:%S")
  status=$1
  duration=$2

  echo $(jq -n \
    --arg task_datetime "$datetime" \
    --arg task_environment "$MERRITT_ECS" \
    --arg task_status "$status" \
    --arg task_label "$label" \
    --arg task_duration "${duration}" \
    '$ARGS.named')
}

task_init() {
  TZ="America/Los_Angeles" date "+ ==> %Y-%m-%d %H:%M:%S: START: $label for $MERRITT_ECS" | tee $statfile
  echo $(make_status "STARTED" "")
  export STARTTIME=$(date +%s)
  if [[ -v SLACK_BOT_SSM ]]
  then
    export SLACK_BOT_TOKEN=$(aws ssm get-parameter --name "${SLACK_BOT_SSM}" --with-decryption --query "Parameter.Value" --output text)
  fi
}

task_complete() {
  local send_sms=${SLACK_ONSUCCESS:-N}
  local icon=${COMPLETE_ICON:-":white_check_mark:"}

  TZ="America/Los_Angeles" date "+ ==> %Y-%m-%d %H:%M:%S: COMPLETE: $label for $MERRITT_ECS $(duration)" | tee -a $statfile
  echo $(make_status "COMPLETE" "$(duration)")

  if [[ "$send_sms" == "Y" ]]
  then
    subject="${icon} Merritt ECS $label for $MERRITT_ECS $(duration)"

    if [[ -v SLACK_BOT_TOKEN ]]
    then
      echo "*${subject}*" > $statfile.message
      echo "" >> $statfile.message
      if [[ -f "$statfile.slack" ]]
      then
        cat $statfile.slack >> $statfile.message
      fi
      ruby slack_message.rb $statfile.message
    else
      aws sns publish --topic-arn "$SNS_ARN" --subject "$subject" \
        --message "$(cat $statfile)"
    fi
  fi
}

task_fail() {
  local send_sms=${SLACK_ONFAIL:-Y}

  TZ="America/Los_Angeles" date "+ ==> %Y-%m-%d %H:%M:%S: FAIL: $label for $MERRITT_ECS $(duration)" | tee -a $statfile
  echo $(make_status "FAIL" "$(duration)")

  subject=":x: FAIL: Merritt ECS $label for $MERRITT_ECS $(duration)"

  if [[ "$send_sms" == "Y" ]]
  then
    if [[ -v SLACK_BOT_TOKEN ]]
    then
      echo "*${subject}*" > $statfile.message
      echo "" >> $statfile.message
      if [[ -f "$statfile.slack" ]]
      then
        cat $statfile.slack >> $statfile.message
      fi
      echo "" >> $statfile.message
      echo "" >> $statfile.message
      ruby slack_message.rb $statfile.message
    else
      aws sns publish --topic-arn "$SNS_ARN" --subject "$subject" \
        --message "$(cat $statfile)"
    fi
  fi
  exit 1
}

duration() {
  duration=$(( $(date +%s) - $STARTTIME ))
  min=$(( $duration / 60 ))
  sec=$(( $duration % 60 ))
  # Pad seconds with a leading zero when < 10
  if [ "$sec" -lt 10 ]; then sec="0$sec"; fi
  echo "($min:$sec sec)"
}

zoo_nodes() {
  if [[ "$MERRITT_ECS" == "ecs-dev" || "$MERRITT_ECS" == "ecs-stg" ]]
  then
    echo "zoo1 zoo2 zoo3"
  elif [[ "$MERRITT_ECS" == "ecs-prd" ]]
  then
    echo "zoo1 zoo2 zoo3 zoo4 zoo5"
  else
    echo "zoo"
  fi
}

zoo_first_node() {
  if [[ "$MERRITT_ECS" == "ecs-dev" || "$MERRITT_ECS" == "ecs-stg" ]]
  then
    echo "zoo1"
  elif [[ "$MERRITT_ECS" == "ecs-prd" ]]
  then
    echo "zoo1"
  else
    echo "zoo"
  fi
}

escalope_secret() {
  aws ssm get-parameter --name "/uc3/mrt/escalope_token" --with-decryption --query "Parameter.Value" --output text
}

escalope_add_block() {
  services=$1
  minutes=$2
  created_by=$3
  comment=$4

  # tstart=$(TZ='America/Los_Angeles' date "+%Y-%m-%dT%H:%M:%S")
  # tend=$(TZ='America/Los_Angeles' date -d "now + ${minutes} minutes" "+%Y-%m-%dT%H:%M:%S")

  payload=$(jq -n \
    --arg hosts "merritt-$MERRITT_ECS" \
    --arg services "$services" \
    --arg start_time "now" \
    --arg end_time "${minutes}m" \
    --arg created_by "$created_by" \
    --arg comment "$comment" \
    '$ARGS.named')
  
  curl -X POST "https://escalope.cdlib.org/api/add_block?CDLCognitoBypass=$(escalope_secret)" \
  -H "Content-Type: application/json" \
  -d "$payload"
}

escalope_remove_block() {
  services=$1
  created_by=$2

  payload=$(jq -n \
    --arg hosts "merritt-$MERRITT_ECS" \
    --arg services "$services" \
    --arg created_by "$created_by" \
    '$ARGS.named')

  curl -X POST "https://escalope.cdlib.org/api/remove_block?CDLCognitoBypass=$(escalope_secret)" \
  -H "Content-Type: application/json" \
  -d "$payload"
}

escalope_update_block() {
  services=$1
  created_by=$2
  minutes=$3

  payload=$(jq -n \
    --arg hosts "merritt-$MERRITT_ECS" \
    --arg services "$services" \
    --arg created_by "$created_by" \
    --arg end_time "${minutes}m" \
    '$ARGS.named')

  curl -X POST "https://escalope.cdlib.org/api/update_block?CDLCognitoBypass=$(escalope_secret)" \
  -H "Content-Type: application/json" \
  -d "$payload"
}
