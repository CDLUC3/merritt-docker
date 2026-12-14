#! /bin/bash

source ./ecs-helpers.sh

export label="Restart Cloud Services"
export statfile="/tmp/restart-cloud-services-log.txt"

task_init

export ECS_STACK_NAME=mrt-${MERRITT_ECS}-stack

if [[ "$MERRITT_ECS" == "ecs-dbsnapshot" ]]
then
  echo " ==> No services to restart"
else
  echo " ==> Redeploying Merritt DB Services"
  service_redeploy store || task_fail
  service_redeploy audit || task_fail
  service_redeploy replic || task_fail
  service_redeploy access || task_fail
  sleep 75

  echo " ==> Begin Service Wait"
  aws ecs wait services-stable --cluster $ECS_STACK_NAME \
    --services audit replic ui inventory || task_fail
  echo " ==> Service Wait Complete"
fi

export SLACK_ONSUCCESS=Y
task_complete