#! /bin/bash

# Pull the lastest version of scripts from the main branch

git clone --depth 1 --filter=blob:none --sparse \
    https://github.com/CDLUC3/merritt-docker.git /tmp/merritt-docker
cd /tmp/merritt-docker
git sparse-checkout set mrt-inttest-services/merritt-ops/scripts
cp -a mrt-inttest-services/merritt-ops/scripts/. /
rm -rf /tmp/merritt-docker
cd /