FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends procps util-linux mawk && rm -rf /var/lib/apt/lists/*
USER ubuntu
ENV TZ=KST-9
WORKDIR /mission
COPY container-entrypoint.sh monitor.sh ./
ENTRYPOINT ["bash","/mission/container-entrypoint.sh"]
