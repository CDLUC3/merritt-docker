# Multi-stage Ruby Dockerfiles to separate the bundle stage from the runtime stage

## Problem

- SecUnit vulnerabilities for "make" and "gcc" appeared in ruby images
- These tools are installed to support bundling

```

```

## Solution: Multi-stage Docker Files

## If your image is a base image... a less elegant solution

## Sample Diffs
- https://github.com/CDLUC3/mrt-admin-sinatra/commit/a744d4dc4115fcf636bc86570b4653eb76fc0867
- https://github.com/CDLUC3/mrt-manifest-gen/commit/b74bbba92f13db4218ded088ae573504c7919bd7
- https://github.com/CDLUC3/merritt-docker/commit/a6bac09e607f55b6050a6cdcfd12862b6883be1d
- https://github.com/CDLUC3/mrt-dashboard/commit/9f4051f28a165bdf392aca82c4276f9bd8bf4d30
