#*********************************************************************
#   Copyright 2021 Regents of the University of California
#   All rights reserved
#*********************************************************************

FROM public.ecr.aws/lambda/ruby:3.4

RUN dnf clean all && \
    dnf -y update && \
    dnf -y upgrade

# Install an os-specific MySQL installation.  
# gcc and make are required to build mysql.
# UC3 ruby code pulls a common gem from github for use in Lambda code.
# RUN yum -y install mysql-devel gcc make git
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

# This structure assumes the following:
#   lambda_function.rb contains a module name LambdaFunctions which contains a class Handler
# That class conforms to the method signature expected for a Lambda.
CMD [ "lambda_function.LambdaFunctions::Handler.process" ]
