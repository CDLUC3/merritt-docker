# Mock ezid and storage service for ingest integration testing

FROM public.ecr.aws/lambda/ruby:3.4 AS build

RUN dnf clean all && \
    dnf -y update && \
    dnf -y install git gcc-c++ make tar xz zip jq yq && \
    dnf -y upgrade

WORKDIR /app

COPY . /app

RUN bundle install

FROM public.ecr.aws/lambda/ruby:3.4

RUN dnf clean all && \
    dnf -y update && \
    dnf -y upgrade

WORKDIR /app

COPY --from=build /app /app

COPY *.rb /app
COPY *.sh /app
COPY data /data
COPY *.md /data
COPY static /data/static
COPY --from=public.ecr.aws/docker/library/mysql:8.4 /usr/bin/mysql /usr/bin/mysql
COPY --from=public.ecr.aws/docker/library/mysql:8.4 /usr/bin/mysqldump /usr/bin/mysqldump

RUN bundle exec ruby generate.rb
RUN chmod 744 *.sh
RUN mkdir /audit_replic_data
RUN touch /audit_replic_data/audit_replic_data.sql

EXPOSE 4567
ENTRYPOINT ["bundle", "exec", "ruby", "app.rb"]
