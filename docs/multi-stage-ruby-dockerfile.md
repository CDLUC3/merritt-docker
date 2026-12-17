# Multi-stage Ruby Dockerfiles to separate the bundle stage from the runtime stage

## Problem

- SecUnit vulnerabilities for "make" and "gcc" appeared in ruby images
- These tools are installed to support bundling of gems with native extensions  

```dockerfile
FROM public.ecr.aws/docker/library/ruby:3.4
RUN apt-get update -y -qq && \
  apt-get install -y build-essential libpq-dev nodejs && \
  apt-get -y upgrade
COPY Gemfile Gemfile
COPY Gemfile.lock Gemfile.lock
RUN bundle install
```

## Solution: Multi-stage Docker Files

```dockerfile
FROM public.ecr.aws/docker/library/ruby:3.4 as build
RUN apt-get update -y -qq && \
  apt-get install -y build-essential libpq-dev nodejs && \
  apt-get -y upgrade
COPY Gemfile Gemfile
COPY Gemfile.lock Gemfile.lock
RUN bundle install

FROM public.ecr.aws/docker/library/ruby:3.4
RUN apt-get update -y -qq && \
  apt-get -y upgrade
COPY --from build /usr/local/bundle /usr/local/bundle
```


## If your image is a base image... a less elegant solution

Add and then remove the linux packages that are not needed at runtime.

```dockerfile
FROM public.ecr.aws/lambda/ruby:3.4

RUN dnf clean all && \
    dnf -y update && \
    dnf -y upgrade

# Install an os-specific MySQL installation.  
# gcc and make are required to build mysql.
COPY * ./

RUN dnf -y install mariadb105-devel gcc make git && \
    gem update bundler && \
    bundle config --local build.mysql2 --with-mysql2-config=/usr/lib64/mysql/mysql_config && \
    bundle config --local silence_root_warning true && \
    bundle config set path 'vendor/bundle' && \
    bundle install && \
    dnf -y remove \
      mariadb105-devel gcc gcc-plugin-annobin annobin-plugin-gcc make git perl-Git \
      glibc-devel libxcrypt-devel kernel6.18-headers && \
    dnf clean all
```

## Sample Diffs
- https://github.com/CDLUC3/mrt-admin-sinatra/commit/a744d4dc4115fcf636bc86570b4653eb76fc0867
- https://github.com/CDLUC3/mrt-manifest-gen/commit/b74bbba92f13db4218ded088ae573504c7919bd7
- https://github.com/CDLUC3/merritt-docker/commit/a6bac09e607f55b6050a6cdcfd12862b6883be1d
- https://github.com/CDLUC3/mrt-dashboard/commit/9f4051f28a165bdf392aca82c4276f9bd8bf4d30
  - This is a rails image (not just ruby)
 
## Rails Image Mystery

When bundling a rails app, more artifacts seem to be retained within the image.

<img width="1166" height="587" alt="image" src="https://github.com/user-attachments/assets/94b1395b-c19d-45d1-b350-feb7e3f90fbb" />

## An interesting note about linux package names (according to ChatGPT)

> For other native gems, install their development headers in gems and their required shared libraries in runtime. For example, libpq-dev is for building pg; libpq5 supplies its runtime library. The exact runtime packages depend on your gems.
