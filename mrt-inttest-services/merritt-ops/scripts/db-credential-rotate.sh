#! /bin/bash

USERMODE=$1

if [[ -z "$USERMODE" ]]
then
  echo "Usage: $0 <readonly|readwrite|dba|super>"
  exit 1
fi

if [[ "$MERRITT_ECS" == "ecs-dev" ]]
then
  if [[ "$USERMODE" == "readwrite" ]]
  then
    echo "Do not reset the readwrite user in dev"
    exit 1
  else
    echo "Other ids do not exist in DEV"
    exit 1
  fi
fi

DBUSER=$(aws ssm get-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-user --query Parameter.Value --output text) || exit

if [[ "$OPS_MODE" == "readwrite" ]]
then
  echo "Resetting database credentials for $DBUSER"
else
  echo "In Stage and Prod, this script should only be run in readwrite mode. Exiting."
  exit 1
fi

if [[ "$DBUSER" == "invro" ]]
then
  DBUSERROTATE="invro2"
elif [[ "$DBUSER" == "invro2" ]]
then
  DBUSERROTATE="invro"
elif [[ "$DBUSER" == "invrw" ]]
then
  DBUSERROTATE="invrw2"
elif [[ "$DBUSER" == "invrw2" ]]
then
  DBUSERROTATE="invrw"
else
  DBUSERROTATE=$DBUSER
fi

NEWPASS=$(openssl rand -base64 32)

if [[ "$DBUSER" != "$DBUSERROTATE" ]]
then
  aws ssm put-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-user --value $DBUSERROTATE --type String --overwrite || exit
fi

if [[ "$USERMODE" == "super" ]]
then
  aws ssm put-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-password-temp --value $NEWPASS --type SecureString || exit
  OPSMODE_PARAM=super /merritt-mysql.sh -e "alter USER '${DBUSERROTATE}'@'%' IDENTIFIED WITH caching_sha2_password BY '$NEWPASS';" || exit
  aws ssm put-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-password --value $NEWPASS --type SecureString --overwrite || exit
  aws ssm delete-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-password-temp || exit
else
  aws ssm put-parameter --name ${SSM_ROOT_PATH}inv/${USERMODE}/db-password --value $NEWPASS --type SecureString --overwrite || exit
  OPSMODE_PARAM=super /merritt-mysql.sh -e "alter USER '${DBUSERROTATE}'@'%' IDENTIFIED WITH caching_sha2_password BY '$NEWPASS';" || exit
fi

OPSMODE_PARAM=$USERMODE /merritt-mysql.sh -e "select user();"