#! /bin/bash

for usermode in readonly readwrite dba super
do
  echo "Validating database credentials for $usermode mode."
  OPSMODE_PARAM=$usermode /merritt-mysql.sh -e "select user();"
done