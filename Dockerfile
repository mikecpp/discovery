# syntax=docker/dockerfile:1
# Device Discovery container image for Raspberry Pi 5 (linux/arm64).
#
# Build (on the Pi or any host with buildx):
#   docker buildx build --platform linux/arm64 -t discovery:rpi5 --load .
#
# Run (host networking so the LAN subnet is visible, NET_RAW for native ICMP):
#   docker run -d --name discovery --restart unless-stopped \
#       --network host --cap-add NET_RAW discovery:rpi5
#   open http://<pi-address>:8080/

ARG NODE_VERSION=22
ARG DEBIAN_RELEASE=bookworm

# ---------------------------------------------------------------- build stage
FROM node:${NODE_VERSION}-${DEBIAN_RELEASE} AS build

RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential cmake ninja-build \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY . .

# Start from defconfig but never try to open a browser inside the container.
RUN sed -e 's/^CONFIG_WEBSERVER_OPEN_BROWSER=y$/# CONFIG_WEBSERVER_OPEN_BROWSER is not set/' \
        defconfig > .config

RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release \
 && cmake --build build \
 && strip build/discovery

# -------------------------------------------------------------- runtime stage
FROM debian:${DEBIAN_RELEASE}-slim AS runtime

# iputils-ping: ICMP fallback when raw/datagram sockets are not permitted.
# libcap2-bin: setcap, so the binary works without running as root.
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        iputils-ping libcap2-bin ca-certificates \
 && rm -rf /var/lib/apt/lists/*

COPY --from=build /src/build/discovery /usr/local/bin/discovery
COPY --from=build /src/README.md /src/docs/INSTALL.md /usr/local/share/doc/discovery/
RUN setcap cap_net_raw+ep /usr/local/bin/discovery

EXPOSE 8080
STOPSIGNAL SIGINT
ENTRYPOINT ["/usr/local/bin/discovery"]
