[HPC Monitor](../README.md) · [简体中文](Release.zh-CN.md)

# Maintain the group build

Keep this repository and its build artifacts within the group. Both contain shared connection settings. Grant access to HPC Access separately. Each member configures their own credentials locally.

## Source map

| Path | Contents |
| --- | --- |
| `Sources/` | SwiftUI panel, AppKit window, menu and polling state |
| `Resources/` | Group routes, read-only collector, icon and app metadata |
| `Tests/` | Synthetic scheduler responses, routing tests and UI states |
| `Tools/` | Icon artwork using the geometry in `Sources/Mark.swift` |
| `Scripts/` | Local build and offline tests |

Review route changes in a separate pull request. Verify destinations, ports, jump hosts and failure handling. When host keys change, confirm them with an administrator before updating HPC Access and the matching SHA-256 digest in `Resources/group.json`. Rebuild after changing bundled resources. Keep all personal profiles and credentials out of Git and CI.

## Before sharing a build

1. From a clean checkout, run `./Scripts/test.zsh` and `./Scripts/build.zsh`. Review `.build/states.png` in light and dark mode, including stale and disconnected states. Refresh both README previews if the panel changes. Use only synthetic data.
2. Test with separate member accounts on direct and shared routes. Check GPU ownership, queues, sleep and wake, and launch at login. Existing allocations are sufficient.
3. Document the tested macOS, chip and Python versions. The build script produces an ad hoc signed Apple silicon app for local use. Before distributing a binary, address the Python dependency, choose an approved signing method and verify the downloaded app on another Mac.
4. For a private prerelease, update both version fields in `Resources/Info.plist`, tag the reviewed commit and attach installation notes, changes, requirements, known issues and checksums for any binaries. Retain the previous working version.
5. Each Mac polls independently. Review the refresh interval with cluster administrators as the group grows.

See [GitHub Releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases) and [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution).
