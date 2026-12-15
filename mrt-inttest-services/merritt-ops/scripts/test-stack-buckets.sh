#!/bin/bash

echo "You must run /set-credentials.sh before running this script"

/list-stack-buckets.sh | egrep "aws s3 .*ls " | while IFS= read -r line
do 
  echo $line
  eval $line
  echo "----------------------------------------"
done