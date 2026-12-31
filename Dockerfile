# syntax=dockerhub.tax.service.gov.uk/docker/dockerfile:1
ARG PYTHON_VERSION
FROM dockerhub.tax.service.gov.uk/python:${PYTHON_VERSION:-3.14}-slim-trixie AS kaf-image
VOLUME /var/lib/docker
COPY files/install-kaf.sh ./
RUN --mount=type=secret,id=aws_access_key_id,env=AWS_ACCESS_KEY_ID \
    --mount=type=secret,id=aws_secret_access_key,env=AWS_SECRET_ACCESS_KEY \
    --mount=type=secret,id=aws_session_token,env=AWS_SESSION_TOKEN \
    ["/bin/bash", "-c", "./install-kaf.sh"]

FROM dockerhub.tax.service.gov.uk/segment/topicctl AS topicctl-image

FROM dockerhub.tax.service.gov.uk/alpine:latest AS build-image

COPY --from=topicctl-image /bin/topicctl /bin/topicctl
COPY --from=kaf-image /usr/bin/kaf /bin/kaf

RUN mkdir /root/.kaf
RUN ln -s /etc/kaf_config /root/.kaf/config
