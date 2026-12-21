# docker-bitcoind
Lightweight, statically-linked bitcoind on Alpine, built from GPG-verified Bitcoin Core source, with signed and attested images.

## Source verification

The build downloads the release source tarball from bitcoincore.org and uses it only if at least 3 of the 8 Guix builder keys in [`keys/`](keys/) signed the release's `SHA256SUMS`, and the tarball matches its hash there. Bitcoin Core's `depends` system then checks every dependency it downloads against a hash in that verified source.

## Verifying an image

Images pushed from `master` are signed keylessly with [cosign](https://github.com/sigstore/cosign) by this repository's GitHub Actions workflow, and carry SLSA provenance and an SBOM. To check that an image was built by that workflow:

```sh
cosign verify docker.io/ofawx/bitcoind:latest \
  --certificate-identity https://github.com/ofawx/docker-bitcoind/.github/workflows/on-push.yml@refs/heads/master \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

To read the provenance (the source commit and the build details) and the SBOM:

```sh
docker buildx imagetools inspect docker.io/ofawx/bitcoind:latest --format '{{ json .Provenance }}'
docker buildx imagetools inspect docker.io/ofawx/bitcoind:latest --format '{{ json .SBOM }}'
```

A signature shows which workflow run and commit built an image. It does not make the build reproducible: the image is compiled with Alpine's toolchain, not upstream's Guix build, so rebuilding it won't give bit-identical binaries.
