# Release Process

## 1. Draft the release

1. Go to **Actions → Release – Draft** in GitHub
2. Select the bump type (`patch`, `minor`, or `major`) and run the workflow from `main`

This bumps versions across podspecs, `Package.swift`, constants files, and `CHANGELOG.md`, then opens a release PR against `main`.

## 2. Merge the release PR

Review and merge the PR. On merge, the **Release – Publish** workflow runs automatically:

- Builds xcframeworks for every kit
- Mirrors each kit subtree to its own repo under `mparticle-integrations/` (and **RoktSDKPlus** to `ROKT/rokt-sdk-plus-ios`)
- Creates GitHub releases and tags (used by SPM consumers)

The repository retains the podspecs, but releases no longer publish to CocoaPods trunk.

> [!NOTE]
> The release GitHub App must be installed on **ROKT** with access to `rokt-sdk-plus-ios` for that mirror push to succeed (same app credentials as `mparticle-integrations` mirrors).

## Post-release verification

- New `v<version>` tag exists on the main repo and all kit mirror repos
- The GitHub releases list the new version and include the expected XCFramework archives
- SPM resolves the new version
