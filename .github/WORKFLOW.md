# Swift package workflow

This repository follows the branch and release flow from [exegia/corpora-template at 32ac02f](https://github.com/exegia/corpora-template/tree/32ac02f). The published product is the macOS Swift package `NSHUI`.

| Pull request target | Accepted source | Required checks |
| --- | --- | --- |
| `dev` (default) | `<type>/<slug>` with a Conventional Commit title, or Dependabot | `guard`, `check`, `Detect hardcoded secrets` |
| `next` | `dev` or the release sync branch | Same as `dev` |
| `release/vX.Y.Z` | Hotfix branch | Same as `dev` |
| `main` | Same-repository `release/vX.Y.Z` matching `VERSION` | Same as `dev`, plus `package` |

## Local verification

Run `make ci` on macOS to run the session tests and compile in release mode. The native round-trip test also runs with `NSHUI_TEST_NATIVE=1 make ci` on a Mac with the development bridge installed. GitHub uses the macOS 26 runner. `make pack` creates a SwiftPM source archive of the committed revision and a SHA-256 checksum in `dist/`.

## Activate the lanes

1. Push the reviewed workflow commit. From that checkout, run `DRY_RUN=1 make repo-bootstrap` to preview the changes. Bootstrap uses the current commit by default. Supply `START_SHA=<full SHA>` to select another published commit.
2. Install the repository’s automation GitHub App with write access to contents, pull requests and workflows. Configure its credentials through Actions secrets `AUTOMATION_APP_ID` and `AUTOMATION_APP_PRIVATE_KEY`. The App token lets promotion PRs trigger required checks and published releases trigger packaging.
3. Supply the installed App’s numeric ID in the following command. Bootstrap creates missing lanes, sets the default to `dev`, enables merge commits, squash and auto-merge, and applies five rulesets by name. Existing lane heads are preserved. Set `DEFAULT_BRANCH=main` if production should be the default instead.

   ```sh
   BYPASS_ACTORS_JSON='[{"actor_id":123456,"actor_type":"Integration","bypass_mode":"always"}]' make repo-bootstrap
   ```

4. Once the App is configured and the lanes exist, enable scheduled promotion with `gh variable set RELEASE_AUTOMATION --body true`. Until then the SwiftPM PR checks run independently of the release App.

## Ship a version

1. Squash feature PRs into `dev`. The daily **Promote to next** workflow computes a patch, minor or major bump from Conventional Commits. A manual dispatch can override it. The workflow opens or updates the promotion PR and requests auto-merge after checks.
2. On promotion to `next`, automation cuts or refreshes the release branch, writes `VERSION` and `CHANGELOG.md`, and opens a draft PR into `main`. Mark it ready and merge it after the checks pass.
3. The release workflow creates `vX.Y.Z` at the merged commit, publishes the GitHub Release and syncs changes back to the integration lanes. **Publish Swift package** tests the tag, builds the library, attaches the source zip and checksum, and reports Swift Package Index membership. Manually dispatch it with an existing release tag to retry asset publication.

## Swift Package Index

After the first stable tag, run `make spi-check` and submit the public repository URL once through [Add a Package](https://swiftpackageindex.com/add-a-package). Once the listing is accepted, the index discovers subsequent tags. [The SPI manifest](../.spi.yml) selects the `NSHUI` DocC target for macOS.
