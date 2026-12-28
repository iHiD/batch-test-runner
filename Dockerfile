FROM alpine:3.24.4@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf AS cmd-builder

# Wine's cmd has no way to trace a batch file, so this stage builds Wine's own
# cmd.exe from the Wine 11.0 sources with the files in worlds-cmd/ added.
RUN apk add --no-cache wine-dev clang22 lld22 patch xz

WORKDIR /build
RUN wget -q https://dl.winehq.org/wine/source/11.0/wine-11.0.tar.xz \
    && echo "c07a6857933c1fc60dff5448d79f39c92481c1e9db5aa628db9d0358446e0701  wine-11.0.tar.xz" | sha256sum -c - \
    && xz -dc wine-11.0.tar.xz | tar -x wine-11.0/programs/cmd \
    && rm wine-11.0.tar.xz
COPY worlds-cmd /build/worlds-cmd
RUN /build/worlds-cmd/build.sh /build/wine-11.0 /build/cmd.exe

FROM alpine:3.24.4@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf

RUN apk update && apk add --no-cache jq wine

# Wine 10.19 segfaults if the prefix is created on overlayfs during `docker build`.
RUN WINEPREFIX=/tmp/wine wineboot --init \
    && wineserver --wait \
    && mv /tmp/wine /root/.wine

WORKDIR /opt/test-runner
COPY . .
COPY --from=cmd-builder /build/cmd.exe /opt/worlds/cmd.exe
ENTRYPOINT ["/opt/test-runner/bin/run.sh"]
