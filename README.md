# docker-bitcoind
Lightweight, statically-linked bitcoind on Alpine, built from GPG-verified Bitcoin Core source, with signed and attested images.

## Source verification

The build downloads the release source tarball from bitcoincore.org and uses it only if at least 3 of the 8 Guix builder keys in [`keys/`](keys/) signed the release's `SHA256SUMS`, and the tarball matches its hash there. Bitcoin Core's `depends` system then checks every dependency it downloads against a hash in that verified source.

## Verifying an image

Each `:X.Y` image is built on its `vX.Y` branch (`:28.1` on `master`, before release branches) and signed keylessly with [cosign](https://github.com/sigstore/cosign) by this repository's GitHub Actions workflow, and carry SLSA provenance and an SBOM. Moving tags (`:latest`, `:core-latest`, `:32`, ...) are the same image (same digest) as the `:X.Y` they point at, so they carry its signature. To check that an image was built by that workflow:

```sh
cosign verify docker.io/ofawx/bitcoind:core-latest \
  --certificate-identity-regexp '^https://github.com/ofawx/docker-bitcoind/.github/workflows/on-push.yml@refs/heads/(master|v[0-9]+[.][0-9]+)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

To read the provenance (the source commit and the build details) and the SBOM:

```sh
docker buildx imagetools inspect docker.io/ofawx/bitcoind:core-latest --format '{{ json .Provenance }}'
docker buildx imagetools inspect docker.io/ofawx/bitcoind:core-latest --format '{{ json .SBOM }}'
```

A signature shows which workflow run and commit built an image. It does not make the build reproducible: the image is compiled with Debian's GCC (cross-compiling for arm64), not upstream's Guix build, so rebuilding it won't give bit-identical binaries.

## Tags

| Tag | Follows | Use it when |
| --- | --- | --- |
| `:latest` | Bitcoin Core 28.1, for now | Existing installs. It isn't updated until it's deliberately moved, so new installs should pick another tag. |
| `:core-latest` | The newest Bitcoin Core release of any version | You want to follow Bitcoin Core as it moves to new major versions. |
| `:32`, `:31`, ... `:28` | The newest release of that major version | You want bug and security fixes without moving to a new major version by surprise. |
| `:32.1`, `:31.3`, ... | Exactly that release, never rebuilt | You want to pin a version. |

Point releases only carry backported fixes; breaking changes come with a new major version. 30.0 brought two that matter when moving to `:30` or later:

- **Legacy wallets:** 30.0 removed legacy (Berkeley DB) wallets and the RPCs that only they had (`dumpprivkey`, `importprivkey`, `importmulti` and others). Before moving a node with a legacy wallet to `:30` or later, back up `wallet.dat` and run `migratewallet` on 28.4, 29.5 or 30.2+ (earlier versions have a migration bug).
- **OP_RETURN data:** 30.0 raised the `-datacarriersize` default from 83 bytes to 100,000, effectively uncapping data in OP_RETURN outputs, and allows several such outputs per transaction. This is relay and mining policy, not consensus. To keep the old limit on 30.0 or later, set `datacarriersize=83` in `bitcoin.conf`.

28.x and 29.x will stop getting releases, so plan a move to `:core-latest` or a newer major tag.

## Releases

- Every Bitcoin Core release gets a `vX.Y` branch whose `VERSION` file says `X.Y`. Pushing it builds, tests and publishes `:X.Y`, once: a tag that is already published is never rebuilt, so its digest never changes under anyone who pinned or verified it.
- After each publish, the workflow points every major tag at the newest signed `X.Y` of that major. It recomputes them from what is published, so they never go backwards. Releases on several lines at once (say 31.4 and 32.2) can be pushed together in any order.
- `:latest` follows the major set in `LATEST_MAJOR` in the workflow. It's empty, so `:latest` stays at 28.1. `:core-latest` follows the highest signed release.
- `master` holds the build that new release branches start from and publishes nothing. Cut a release branch from `master` and bump `VERSION`, so build fixes and base image bumps reach every line's next release. If a line needs a different build, cut from that line's previous branch instead.
