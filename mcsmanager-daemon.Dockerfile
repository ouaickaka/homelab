FROM githubyumao/mcsmanager-daemon:latest

RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends openjdk-21-jre-headless && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*
