# Release Process

## 1. Draft the release

1. Go to **Actions → Release – Draft** in GitHub
2. Select the bump type (`patch`, `minor`, or `major`) and run the workflow from `main`

This bumps versions across podspecs, `Package.swift`, constants files, and `CHANGELOG.md`, then opens a release PR against `main`.

## 2. Merge the release PR

Review and merge the PR. On merge, the **Release – Publish** workflow runs automatically:

- Runs a preflight check verifying every kit destination repo exists, has `rokt-releases` installed with `contents:write`, and is either empty (for a new track) or fast-forwardable from its existing mirror history
- Builds xcframeworks for every kit
- Mirrors each kit subtree to its own repo under `mparticle-integrations/` (and **RoktSDKPlus** to `ROKT/rokt-sdk-plus-ios`), pushing initial commits directly to `refs/heads/main` on an empty destination repo without requiring `mirror_force_push_main`
- Creates GitHub releases and tags (used by SPM consumers)
- Writes a consolidated **Release Summary** table with every kit's `Mirror & Release` result so a half-published release is immediately visible

The repository retains the podspecs, but releases no longer publish to CocoaPods trunk.

> [!NOTE]
> New kit track destination repos must be created completely empty (no README, `.gitignore`, or license) with the `rokt-releases` GitHub App installed (including on **ROKT** for `rokt-sdk-plus-ios`).
> To time the preflight job and its serial `git subtree split` checks against the 25-minute job timeout without running macOS builds or mirroring, dispatch **Release – Publish** manually with `dry_run: true` and `preflight_only: true`.

## Post-release verification

- New `v<version>` tag exists on the main repo and all kit mirror repos
- The GitHub releases list the new version and include the expected XCFramework archives
- SPM resolves the new version
