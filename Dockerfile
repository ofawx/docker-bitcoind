FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e AS build

RUN apk --no-cache add \
        autoconf \
        automake \
        bash \
        boost-dev \
        coreutils \
        cmake \
        curl \
        git \
        gnupg \
        libevent-dev \
        libffi-dev \
        libtool \
        openssl-dev \
    && apk --no-cache add --update alpine-sdk build-base

ARG VERSION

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

RUN cd /bitcoin/depends; make NO_QT=1 -j"$(($(nproc)+1))"

# zlib.net only serves the newest release, so fetch from the GitHub release.
# The hash is of the tarball signed by Mark Adler (key 783FCD8E58BCAFBA).
RUN wget https://github.com/madler/zlib/releases/download/v1.4/zlib-1.4.tar.gz && \
    echo "02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584  zlib-1.4.tar.gz" | sha256sum -c && \
    mkdir -p /usr/src && tar zxf zlib-1.4.tar.gz -C /usr/src && \
    cd /usr/src/zlib-1.4 && ./configure && make -j"$(($(nproc)+1))" && make -j"$(($(nproc)+1))" install

RUN export CONFIG_SITE=/bitcoin/depends/$(/bitcoin/depends/config.guess)/share/config.site && \
    cd /bitcoin; ./autogen.sh; \
    ./configure --disable-ccache \
    --disable-maintainer-mode \
    --disable-dependency-tracking \
    --enable-reduce-exports --disable-bench \
    --disable-tests \
    --disable-gui-tests \
    --without-gui \
    --without-miniupnpc \
    CFLAGS="-O2 -g0 --static -static -fPIC" \
    CXXFLAGS="-O2 -g0 --static -static -fPIC" \
    LDFLAGS="-s -static-libgcc -static-libstdc++ -Wl,-O2"

RUN make -j"$(($(nproc)+1))" && \
    make -j"$(($(nproc)+1))" install

FROM alpine:3.25@sha256:deacde40308b959536d03736c06b3d40e090189155a25fe244ec5c606cf9dc2e
COPY --from=build /usr/local /usr/local
COPY --from=build /bitcoin/share/examples/bitcoin.conf /.bitcoin/bitcoin.conf

VOLUME ["/.bitcoin"]

LABEL org.opencontainers.image.source="https://github.com/ofawx/docker-bitcoind"
EXPOSE 8332 8333 18332 18333 18444

ENTRYPOINT ["/usr/local/bin/bitcoind", "-printtoconsole"]
