#*********************************************************************
#   Copyright 2021 Regents of the University of California
#   All rights reserved
#*********************************************************************
FROM public.ecr.aws/lambda/ruby:3.4 as build

RUN dnf clean all && \
    dnf -y update && \
    dnf -y install gcc-c++ make tar patch && \
    dnf -y upgrade

WORKDIR /var/task

COPY . /var/task

RUN bundle install

FROM public.ecr.aws/lambda/ruby:3.4

WORKDIR /var/task

COPY --from=build /var/task /var/task

# https://serverfault.com/questions/683605/docker-container-time-timezone-will-not-reflect-changes
ENV TZ=America/Los_Angeles
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

EXPOSE 8098

ENTRYPOINT ["bundle", "exec", "ruby", "callback.rb"]