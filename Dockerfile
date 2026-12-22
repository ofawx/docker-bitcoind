# The build stage always runs on the build machine's own architecture and
# cross-compiles for the target, so multi-arch builds never compile under
# QEMU emulation (which is what made arm64 builds slow and run out of RAM).
FROM --platform=$BUILDPLATFORM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS build

ARG TARGETARCH
ARG VERSION
# Parallel compile jobs; default is one per CPU. Each C++ job can take
# 1-1.5 GB of RAM, so pass e.g. --build-arg JOBS=2 on small machines.
ARG JOBS=

RUN case "$TARGETARCH" in \
        amd64) echo x86_64-linux-gnu > /host ;; \
        arm64) echo aarch64-linux-gnu > /host ;; \
        *) echo "unsupported TARGETARCH: $TARGETARCH" >&2; exit 1 ;; \
    esac; \
    HOST=$(cat /host); \
    apt-get update && apt-get install -y --no-install-recommends \
        bison \
        build-essential \
        ca-certificates \
        cmake \
        curl \
        gnupg \
        make \
        patch \
        pkg-config \
        python3 \
        xz-utils \
    && if ! command -v "$HOST-g++" >/dev/null; then \
        apt-get install -y --no-install-recommends \
            "g++-$(echo "$HOST" | tr _ -)" \
            "binutils-$(echo "$HOST" | tr _ -)"; \
    fi \
    && rm -rf /var/lib/apt/lists/*

# Builder keys from bitcoin-core/guix.sigs; see keys/README.md.
COPY keys/ /keys/

# Fetch the release source tarball and accept it only if at least
# MIN_GOOD_SIGS of the pinned builders signed SHA256SUMS and the tarball
# matches its hash there. The depends packages are then checked against the
# hashes in depends/packages/*.mk, so they are covered too.
ARG MIN_GOOD_SIGS=3
RUN set -eu; \
    url="https://bitcoincore.org/bin/bitcoin-core-$VERSION"; \
    tarball="bitcoin-$VERSION.tar.gz"; \
    cd /tmp; \
    curl -fsSL --proto '=https' -O "$url/SHA256SUMS" -O "$url/SHA256SUMS.asc" -O "$url/$tarball"; \
    export GNUPGHOME="$(mktemp -d)"; \
    gpg --batch --quiet --import /keys/*.gpg; \
    # SHA256SUMS.asc holds one signature per builder. Check each on its own:
    # gpg 2.5 stops at the first signature from a key it doesn't have.
    awk '/^-----BEGIN PGP SIGNATURE-----/ { n++ } n { print > ("sig." n ".asc") }' SHA256SUMS.asc; \
    for sig in sig.*.asc; do \
        gpg --batch --status-fd 1 --verify "$sig" SHA256SUMS 2>/dev/null || true; \
    done > gpg-status; \
    signers="$(awk '$2 == "NEWSIG" { ok = 0 } \
        $2 == "GOODSIG" || $2 == "EXPKEYSIG" { ok = 1 } \
        $2 == "VALIDSIG" && ok { print $12; ok = 0 }' gpg-status | sort -u)"; \
    echo "Good signatures from pinned builder keys:"; echo "$signers"; \
    test "$(echo "$signers" | grep -c .)" -ge "$MIN_GOOD_SIGS"; \
    line="$(awk -v f="$tarball" '$2 == f' SHA256SUMS)"; \
    test -n "$line"; \
    echo "$line" | sha256sum -c; \
    mkdir /bitcoin; \
    tar -xzf "$tarball" -C /bitcoin --strip-components=1; \
    rm -rf "$GNUPGHOME" /tmp/SHA256SUMS* /tmp/sig.*.asc /tmp/gpg-status "/tmp/$tarball"

WORKDIR /bitcoin

# Static dependencies (boost, libevent, zeromq, sqlite), no GUI, IPC or USDT.
# depends checks each download against the hashes in depends/packages/*.mk.
RUN make -C depends -j"${JOBS:-$(nproc)}" HOST="$(cat /host)" \
        NO_QT=1 NO_QR=1 NO_IPC=1 NO_USDT=1

# Fully static binaries, so they run on the musl-based Alpine runtime image.
RUN cmake -B build \
        --toolchain "depends/$(cat /host)/toolchain.cmake" \
        -DCMAKE_EXE_LINKER_FLAGS="-static" \
        -DBUILD_TESTS=OFF \
        -DBUILD_BENCH=OFF \
        -DBUILD_GUI=OFF \
        -DBUILD_BITCOIN_BIN=OFF \
        -DBUILD_TX=ON \
        -DBUILD_UTIL=ON \
        -DENABLE_WALLET=ON \
        -DBUILD_WALLET_TOOL=ON \
        -DENABLE_IPC=OFF \
        -DWITH_ZMQ=ON \
        -DINSTALL_MAN=OFF \
    && cmake --build build -j"${JOBS:-$(nproc)}" \
    && cmake --install build --prefix /out --strip

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
COPY --from=build /out /usr/local
COPY --from=build /bitcoin/share/examples/bitcoin.conf /.bitcoin/bitcoin.conf

VOLUME ["/.bitcoin"]

LABEL org.opencontainers.image.source="https://github.com/ofawx/docker-bitcoind"
EXPOSE 8332 8333 18332 18333 18444

ENTRYPOINT ["/usr/local/bin/bitcoind", "-printtoconsole"]
