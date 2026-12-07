# syntax=docker/dockerfile:1

ARG BUILD_IMAGE=python:3.15.2-slim-trixie
ARG RUNTIME_IMAGE=alpine:3.25.0

# Cross-compiles on the build machine's architecture, so no emulation is needed here.
FROM --platform=$BUILDPLATFORM ${BUILD_IMAGE} AS build

# renovate: datasource=pypi depName=ziglang
ARG ZIG_VERSION=0.17.1
# renovate: datasource=github-release-attachments depName=amadvance/snapraid
ARG SNAPRAID_VERSION=v15.2
ARG SNAPRAID_SHA256=0740169f66c506c29846a5aef57d2b11ffe5c354c5bb0ba260f2b5f328f985c5
# renovate: datasource=github-release-attachments depName=amadvance/snapraid-daemon
ARG DAEMON_VERSION=v2.2
ARG DAEMON_SHA256=b14a7240b3e50527fa790f58c12e47387bbdb6574888ae4d757d75fc90b94cea
ARG TARGETARCH

RUN apt-get update \
 && apt-get install -y --no-install-recommends make zip \
 && pip install --no-cache-dir "ziglang==${ZIG_VERSION}" \
 && ln -s "$(python -c 'import os, ziglang; print(os.path.dirname(ziglang.__file__))')/zig" /usr/local/bin/zig

ADD --checksum=sha256:${SNAPRAID_SHA256} https://github.com/amadvance/snapraid/releases/download/${SNAPRAID_VERSION}/snapraid-${SNAPRAID_VERSION#v}.tar.gz /src/snapraid.tar.gz
ADD --checksum=sha256:${DAEMON_SHA256} https://github.com/amadvance/snapraid-daemon/releases/download/${DAEMON_VERSION}/snapraid-daemon-${DAEMON_VERSION#v}.tar.gz /src/daemon.tar.gz

RUN <<'EOF'
set -eu
case "$TARGETARCH" in
  amd64) arch=x86_64 ;;
  arm64) arch=aarch64 ;;
  *) echo "unsupported architecture: $TARGETARCH" >&2; exit 1 ;;
esac
export CC="zig cc -target ${arch}-linux-musl" AR="zig ar" RANLIB="zig ranlib"
configure="./configure --build=$(uname -m)-pc-linux-gnu --host=${arch}-linux-gnu --prefix=/usr --sysconfdir=/etc"

mkdir -p /src/snapraid /src/daemon
tar -xzf /src/snapraid.tar.gz -C /src/snapraid --strip-components=1
tar -xzf /src/daemon.tar.gz -C /src/daemon --strip-components=1

cd /src/snapraid
$configure CFLAGS="-O2" LDFLAGS="-s"
make -j"$(nproc)"
make DESTDIR=/out/snapraid install

cd /src/daemon
# civetweb uses __DATE__, which zig rejects by default
$configure --with-init-type=systemd --with-systemdsystemunitdir=/usr/lib/systemd/system \
  CFLAGS="-O2 -Wno-date-time" LDFLAGS="-s"
make -j"$(nproc)"
make DESTDIR=/out/daemon install
cp snapraidd.conf.example /out/daemon/usr/share/snapraidd/
EOF

# Plain files for packaging: docker build --target dist --output type=local,dest=dist .
FROM scratch AS dist
COPY --from=build /out/ /

FROM ${RUNTIME_IMAGE}
# curl (notifications), docker-cli (container pausing) and smartmontools are run by the daemon and engine
RUN apk add --no-cache ca-certificates curl docker-cli smartmontools tzdata
COPY --from=build /out/snapraid/ /
COPY --from=build /out/daemon/ /
RUN mkdir -p /config /var/log/snapraid
EXPOSE 7627
ENTRYPOINT ["/usr/bin/snapraidd", "--foreground"]
CMD ["--conf", "/config/snapraidd.conf", "--engine-conf", "/config/snapraid.conf"]
