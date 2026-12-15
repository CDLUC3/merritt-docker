#!/bin/bash

/list-stack-buckets.sh | egrep "aws s3 .*ls " | while IFS= read -r line
do 
  echo $line
  eval $line
done