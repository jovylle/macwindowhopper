# 0003. Open source: no obfuscation, no secrets in the repository

## Context

The repository is public and the app is open source. Its code can be read by anyone, including the code that builds the
report request and the key header. The support endpoint needs a key that the app sends so the server knows which source a
report comes from.

## Decision

- The source is not encrypted or obfuscated. Protection comes from the server (rate limits, strict schema, audit log),
  not from hiding the client code or the key. `docs/PRIVACY.md` says the same.
- Secrets stay out of the repository: signing certificates, notary credentials, the support key and the support
  endpoint. They come from the maintainer's keychain or from repository secrets, and the build reads them from the
  environment (`MWH_SUPPORT_URL`, `MWH_SUPPORT_KEY`). Nothing is written to a tracked file.
- A key built into the app is treated as public, and the app's behavior is written so that it does not matter who reads
  it: the key only goes in the request header, and it is never printed.

## Consequences

- Anyone can read the report code and the endpoint path. That is acceptable because the endpoint validates its input.
- A leaked key can send some reports. The maintainer can rotate it on the server and rebuild.
- Reviewers can check the security claims in `SECURITY.md` and `docs/PRIVACY.md` against the code. `scripts/check.sh`
  does not scan for secrets, so the maintainer reviews the diff before each release.
- No obfuscation tooling is added, and none is a dependency.
