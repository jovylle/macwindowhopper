# Contributing

Thanks for looking at MacWindowHopper. It is a small macOS app with no dependencies, and it aims to stay that way.

## Set up

You need the Xcode Command Line Tools (Swift 5.9 or later) on macOS 13 or later.

```sh
scripts/check.sh        # the one check: release build with warnings as errors, unit tests, static rules
scripts/build-app.sh    # build/MacWindowHopper.app (signed with your local identity if scripts/setup-signing.sh was run, else ad hoc; does not launch it)
```

`scripts/check.sh` must pass with zero warnings before you open a pull request. It builds into `.build-check` and runs
the tests in `.build-check-test`, so it does not touch a `build/` app you may have running.

## Branches and pull requests

- `develop` is the integration branch. Branch from it and open pull requests **into `develop`**.
- `master` gets release merges from `develop`. Releases are tagged on `master` (see [docs/RELEASING.md](docs/RELEASING.md)).
- Keep a pull request to one change. Say what changed, which checks you ran, and what you could not check (the template
  asks for this).
- CI runs `scripts/check.sh` on every push and pull request to `develop` and `master`.

## Code rules

These come from [AGENTS.md](AGENTS.md), which is the detailed version.

- Pure logic goes in `Sources/MacWindowHopperCore/`, with a test in `Tests/MacWindowHopperCoreTests/`. Core imports no
  AppKit, ApplicationServices, SwiftUI, Carbon or IOKit. `scripts/check.sh` enforces this.
- The app target (`Sources/MacWindowHopper/`) stays thin around AppKit, Accessibility and the event tap.
- Every Swift file starts with a header comment: what the file does, then a `Gotchas:` list. Keep it current.
- No `try!`, `as!`, force unwraps, `@unchecked Sendable`, `unsafeBitCast` or lint suppressions. Use `guard` and type
  checks. `scripts/check.sh` checks most of these.
- Zero warnings. The build uses `-warnings-as-errors`.
- Settings are one Core struct (`WindowFilterOptions`). Add fields there rather than new functions.
- Do not sort windows by CG z-order. Recency lives in `MRUOrdering`.

## Adding a rule to the window filter

1. Add the rule to `WindowFilter.swift`, and add a `RejectionReason` case with a raw value that matches the text
   `--list --all` prints. Put the rule in the order the file's header describes (identity, then state, then geometry).
2. Add a test in `Tests/MacWindowHopperCoreTests/WindowFilterTests.swift` for a window the rule drops and one it keeps.
   Use Swift Testing (`@Test`, `#expect`), as the existing tests do.
3. Run `scripts/check.sh`.
4. If the rule changes what the user sees, update the README (Default behavior) and the CHANGELOG.

## Dependencies

Do not add a dependency (Swift package, Homebrew formula, npm package or anything else) without opening an issue first
and agreeing on it. The project has no dependencies on purpose.

## Commit messages and pull requests

Write a short imperative subject and, if it helps, a body that says why. Do not add attribution trailers for AI tools
to commit messages or pull request descriptions.

## Reporting bugs

Use the bug form. Paste the output of **Copy diagnostics** from the Diagnostics window. Remove window titles before you
share any `--list --all` output.

## Security

Do not open a public issue for a security problem. See [SECURITY.md](SECURITY.md).

## Conduct

Everyone takes part under the [Code of Conduct](CODE_OF_CONDUCT.md).
