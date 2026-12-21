# Builder keys

The build accepts the Bitcoin Core source tarball only if at least 3 of these keys signed the release's `SHA256SUMS`. The keys belong to long-standing Guix builders, who each rebuild the release independently and sign the hashes they get.

These files are unchanged copies from [bitcoin-core/guix.sigs `builder-keys/`](https://github.com/bitcoin-core/guix.sigs/tree/00645302682064b616fa3176a8af10d59e9b9981/builder-keys), at commit `00645302682064b616fa3176a8af10d59e9b9981`.

| File | Primary key fingerprint |
| --- | --- |
| `0xb10c.gpg` | `982A 193E 3CE0 EED5 35E0  9023 188C BB26 4841 6AD5` |
| `achow101.gpg` | `1528 1230 0785 C964 44D3  334D 1756 5732 E08E 5E41` |
| `Emzy.gpg` | `9EDA FF80 E080 6596 04F4  A76B 2EBB 056F D847 F8A7` |
| `guggero.gpg` | `F4FC 70F0 7310 0284 24EF  C20A 8E42 5659 3F17 7720` |
| `laanwj.gpg` | `71A3 B167 3540 5025 D447  E8F2 7481 0B01 2346 C9A6` |
| `pinheadmz.gpg` | `E617 73CD 6E01 040E 2F1B  D78C E7E2 984B 6289 C93A` |
| `sedited.gpg` | `A8FC 55F3 B04B A314 6F34  92E7 9303 B33A 3052 24CB` |
| `willcl-ark.gpg` | `67AA 5B46 E7AF 7805 3167  FE34 3B8F 814A 7842 18F8` |

Signatures from keys that have since expired still count, since expiry says nothing about whether the key leaked. Signatures from revoked keys don't count. If a bump fails with too few good signatures, check who signed that release's `SHA256SUMS.asc` before you swap keys here.
