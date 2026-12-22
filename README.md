# docker-bitcoind
Lightweight, statically-linked bitcoind on Alpine, built from GPG-verified Bitcoin Core source, with signed and attested images.

## Source verification

The build downloads the release source tarball from bitcoincore.org and uses it only if at least 3 of the 8 Guix builder keys in [`keys/`](keys/) signed the release's `SHA256SUMS`, and the tarball matches its hash there. Bitcoin Core's `depends` system then checks every dependency it downloads against a hash in that verified source.

## Where to pull from

Images are published to two registries, with the same digest, provenance and SBOM, and signed in both:

- Docker Hub: `docker pull ofawx/bitcoind`
- GitHub Container Registry: `docker pull ghcr.io/ofawx/bitcoind` (28.4 and later)

## Verifying an image

Each `:X.Y` image is built from `master`, or from a branch for its major version or release, and signed keylessly with [cosign](https://github.com/sigstore/cosign) by this repository's GitHub Actions workflow, and carries SLSA provenance and an SBOM. Moving tags (`:latest`, `:32`, ...) are the same image (same digest) as the `:X.Y` they point at, so they carry its signature. To check that an image was built by that workflow (with cosign 3 or later; cosign 2 doesn't find these signatures):

```sh
cosign verify docker.io/ofawx/bitcoind:latest \
  --certificate-identity-regexp '^https://github.com/ofawx/docker-bitcoind/.github/workflows/on-push.yml@refs/heads/(master|[0-9]+[.]x|v[0-9]+[.][0-9]+)$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

To read the provenance (the source commit and the build details) and the SBOM:

```sh
docker buildx imagetools inspect docker.io/ofawx/bitcoind:latest --format '{{ json .Provenance }}'
docker buildx imagetools inspect docker.io/ofawx/bitcoind:latest --format '{{ json .SBOM }}'
```

A signature shows which workflow run and commit built an image. It does not make the build reproducible: the image is compiled with Debian's GCC, not upstream's Guix build, so rebuilding it won't give bit-identical binaries.

## Tags

| Tag | Points at |
| --- | --- |
| `:latest` | The newest Bitcoin Core release published here |
| `:32`, `:31`, `:30`, `:29`, `:28` | The newest release of that major version published here |
| `:32.1`, `:31.3`, ... | Exactly that release; never rebuilt |

Point releases carry backported fixes only. Breaking changes come with a new major version, so a major tag gets fixes without moving you to a new major version.

`:latest` moves to each new major version when it is published. It used to be 28.1 and is now past 30.0, which removed legacy wallets: if you used `:latest` with a wallet, read the next section before updating. To choose when you move, use a major or exact version tag instead.

## Upgrading from 28.x or 29.x to 30.0 or later

Changes in 30.0 that can affect an existing node:

- **Legacy wallets are no longer loaded.** 30.0 removed legacy (Berkeley DB) wallets. A legacy wallet isn't changed or deleted: the node starts without it and logs `The wallet appears to be a Legacy wallet, please use the wallet migration tool`. Migrate it to a descriptor wallet as described below.
- **Legacy-only RPCs are removed:** `addmultisigaddress`, `dumpprivkey`, `dumpwallet`, `importaddress`, `importmulti`, `importprivkey`, `importpubkey`, `importwallet`, `newkeypool`, `sethdseed` and `upgradewallet`.
- **OP_RETURN policy:** the `-datacarriersize` default rose from 83 bytes to 100,000, and a transaction may have more than one OP_RETURN output. This is relay and mining policy, not consensus. To keep the old limit, set `datacarriersize=83` in `bitcoin.conf`.
- **coinstatsindex:** if enabled, it is rebuilt from scratch on the first start.

To migrate legacy wallets:

1. Stop the node, and back up the `wallets` folder in its data directory. Older data directories may have no `wallets` folder: back up `wallet.dat` in the data directory itself.
2. Run the command below, replacing `/mnt/user/bitcoin/core` with the folder you mount at `/root/.bitcoin` (in the Unraid template, "Data"). It starts bitcoind with networking off, runs `migratewallet` on every wallet in the data directory, and stops.

   ```sh
   docker run --rm -v /mnt/user/bitcoin/core:/root/.bitcoin --entrypoint sh ofawx/bitcoind:latest -c 'bitcoind -connect=0 -listen=0 -printtoconsole=0 & bitcoin-cli -rpcwait -rpcwaittimeout=900 listwalletdir | sed -n "s/.*\"name\": \"\(.*\)\".*/\1/p" | while read -r w; do echo "Wallet \"$w\":"; bitcoin-cli -named migratewallet wallet_name="$w"; done; bitcoin-cli stop; wait'
   ```

   For each wallet migrated, it prints the wallet's name and the path of the backup `migratewallet` made of it (`*.legacy.bak`). `This wallet is already a descriptor wallet` means that wallet needed nothing. An encrypted wallet can't be migrated this way: start the node and run `bitcoin-cli -named migratewallet wallet_name=NAME passphrase=PASSPHRASE`.
3. Start the node on the new image.

Don't migrate with an image older than 28.4, 29.3 or 30.2: those releases fixed migration of unnamed legacy wallets.

Bitcoin Core fixes only its recent major versions; see its [lifecycle page](https://bitcoincore.org/en/lifecycle/) for which still get fixes.

## Releases

- Merging a new `VERSION` to `master` builds, tests and publishes that version and tags the commit `vX.Y`, once: a version that is already published is never rebuilt, so its digest never changes under anyone who pinned or verified it. Other changes to `master` publish nothing.
- A later release of an older major version is published the same way from an `N.x` branch. For 28.5, cut `28.x` from the `v28.4` tag, bring over the current workflow from `master`, and bump `VERSION`.
- After each publish, the workflow points every major tag at the newest signed `X.Y` of that major. It recomputes them from what is published, so they never go backwards.
- `:latest` follows the highest signed release of any major version. A later release of an older major version doesn't move it back.
