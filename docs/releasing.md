# Releasing gh-pr-digest

Everything about cutting a release: the steps, what the tooling does behind
them, and how to write the changelog entries that become the release notes.

## 1. The steps

1. **Write changelog entries as part of each change**, under the
   `## [Unreleased]` heading at the top of [`CHANGELOG.md`](../CHANGELOG.md).
   Write them while the context is fresh, not at release time. See
   [§3](#3-writing-changelog-entries) for what to write.
2. **Preview the release:**

   ```bash
   cargo install cargo-release   # once
   cargo release patch           # or minor / major
   ```

   cargo-release is dry-run by default and has no interactive prompts. The
   preview shows the version bump and the changelog rollover. It fails if the
   Unreleased section is empty or CI has not passed for the current commit, so
   push first and wait for the CI workflow. Checking CI needs network access and
   a logged-in `gh`.
3. **Perform it:**

   ```bash
   cargo release patch -x
   ```

   `-x`/`--execute` is the confirmation step. Without it nothing happens, which
   is the most common way to conclude the release "didn't work". The release
   commit and tag are signed, so your Git signing key must be available.
4. **Wait for the workflow.** Pushing the tag starts
   [`release.yml`](../.github/workflows/release.yml), which builds every target
   and publishes the GitHub release with its notes and binaries. Nothing else to
   do.

**Never create or publish a release in the GitHub web UI.** The workflow
creates the release itself, and fails if it finds one already published for
the tag.

Releases are cut from `master` with a clean working tree; cargo-release
refuses otherwise.

Rust is pinned in [`rust-toolchain.toml`](../rust-toolchain.toml) so a new stable
release cannot change results between a local run and GitHub. Upgrade it as its
own change.

Run `bash scripts/validate.sh` for the complete checks: formatting, Clippy, tests,
and isolated installer tests. CI runs the same script on pull requests and pushes
to `master`, the release hook runs it before tagging, and the release workflow
runs it before building.

## 2. What happens behind the steps

### The changelog rolls over inside the release commit

`pre-release-replacements` in [`release.toml`](../release.toml) edit
`CHANGELOG.md` before cargo-release commits the version bump:

- `## [Unreleased]` becomes `## [0.2.0] - 2026-09-20`;
- a fresh, empty `## [Unreleased]` is inserted above it;
- the compare links at the bottom of the file gain a line for the new version.

Because this happens in the `chore(release)` commit, the tag already contains
the finished section. The file is cumulative: every release adds a section and
nothing is ever replaced.

### An empty section blocks the release

The `pre-release-hook`, [`scripts/pre-release.sh`](../scripts/pre-release.sh),
runs [`scripts/release-notes.sh`](../scripts/release-notes.sh) on the section
being released and aborts if it has no entries. The check runs before the tag
exists, where adding the missing entry is cheap; after the tag is pushed,
fixing it means deleting and re-pushing the tag.

### Missing CI blocks the release

The same hook asks GitHub for a successful `ci.yml` run on `master` for `HEAD`.
Unpushed commits, a run still in progress, and a failed run all stop the release
before the commit and tag exist. The version bump commit is created afterwards,
so it has no CI result yet; the release workflow validates it.

### The workflow publishes last

On a pushed `v*` tag, the workflow:

1. verifies the tag matches the Cargo version and runs the shared validation;
2. builds all five targets — Linux (musl) and macOS on amd64 and arm64, and
   Windows on amd64 — each as a bare binary named for its `<os>-<arch>`. A Linux
   binary that is not static fails the build;
3. writes one `checksums.txt` covering all of them;
4. extracts that version's section from `CHANGELOG.md` as the notes, failing if
   it is empty;
5. creates the release **as a draft** with every binary attached;
6. makes it public, marked as a prerelease if the version has a suffix such as
   `-rc.1`, so the installers never pick it as the latest release.

The build matrix waits for validation. A manually pushed tag cannot bypass the
version check or test suite. Manual workflow runs perform validation and builds
but never publish, even when dispatched against a tag.

Validation and build jobs use read access to repository contents. Only the
publication job receives `contents: write` on GitHub's built-in token, so no
additional release secret is required.

Publishing last matters because both installers resolve the latest release
the moment it is public: `gh extension install` picks the binary matching its
platform suffix, and `install.sh` follows `releases/latest`. A release that
went public before its uploads finished would fail both — and a flaky runner
could leave it permanently missing one platform.

GitHub cannot trigger a workflow when a draft is saved (only on publish), so
there is no way to "write notes in the UI, then build". That is why the notes
live in `CHANGELOG.md` and the workflow owns the whole release.

## 3. Writing changelog entries

The notes are for **someone upgrading**, not someone reading the diff. Commit
messages already explain the code to future maintainers; the changelog tells
users what changed for them.

### What a version's section can contain

All parts are optional; use what the release needs, in this order.

| Part | Use it when |
| --- | --- |
| Lead paragraph | Big releases only. One to three sentences: what happened and why. |
| `**Upgrading:**` note | The user must *do* something — change a flag they pass, re-authenticate, update a script that parses the output. |
| `### Added` | Something new to use: a flag, output section, filter, platform, install method. |
| `### Changed` | Something existing behaves differently: defaults, output format, exit codes, performance. |
| `### Deprecated` | Still works, but will be removed later. |
| `### Removed` | Gone: a dropped flag, platform, or install method. |
| `### Fixed` | A bug that happened — or one that could have. |
| `### Security` | Anything about a vulnerability, including dependency bumps made for one. |

Omit empty headings. Start an entry with `**Behaviour change:**` when it could
surprise someone who upgrades without reading further — anything that changes
the Markdown it emits or its exit codes, since scripts may depend on both.

### What gets an entry

The deciding question is **would someone upgrading notice this, or need to act
on it?** — not what type of commit it was.

- A `refactor` that makes a large PR download noticeably faster gets an entry.
  A `build` change that adds a platform binary gets one.
- A rename, test restructuring, CI change, or most docs changes do not. They
  are already in `git log`, which the compare links cover.

**Hardening counts as a fix.** A change that closes a failure mode nobody has
hit yet belongs under Fixed if you can finish this sentence:

> Before this, ___ could happen when ___.

Write it with "could", so it claims nothing that did not happen:

```markdown
- A comment containing a code fence could swallow every thread rendered after it.
```

If the only honest description is "the logic is tighter" or "more robust",
with no concrete condition, it gets no entry. Bullets like "Improved
stability" tell the reader nothing and teach them to skip the notes.

Leave out commit hashes and file paths.

### When a release has only internal changes

Usually, don't release: nothing reaches users, and the work ships with the
next release that does. If you want to release anyway, write one honest line,
which also tells users upgrading is optional:

```markdown
### Changed

- Internal refactoring only; no change in behaviour.
```

### Example

An illustrative section, not a real release:

```markdown
## [0.2.0] - 2026-10-01

Resolved threads are now hidden by default, since they are rarely what a
digest is read for.

**Upgrading:** pass `--status all` to get the previous output.

### Added

- `--since <date>` skips comments older than the given date.

### Changed

- **Behaviour change:** `--status` defaults to `open`, so resolved review
  threads are omitted unless you pass `--status all` or `--status resolved`.

### Fixed

- A comment containing a code fence could swallow every thread rendered after
  it.
```

## 4. Gotchas and recovery

- **Keep exactly one `## [Unreleased]` heading and `[Unreleased]: ...` link.**
  The rollover matches those complete lines and refuses missing or duplicate
  matches. Mentions of `Unreleased` or `ReleaseDate` in prose are safe.
- **Dates are UTC.** Depending on the time of day, a release can carry a date
  one day off from your local calendar.
- **The hook refused an `-x` release.** The version bump and changelog rollover
  were already written when the hook ran, so `Cargo.toml`, `Cargo.lock` and
  `CHANGELOG.md` are left modified. Nothing was committed or tagged; discard
  them with `git restore Cargo.toml Cargo.lock CHANGELOG.md`, fix the
  cause, and run again. Previewing first avoids this — the dry run makes the same
  checks without writing anything.
- **Tag signing failed** (`error: unable to sign the tag`). The
  `chore(release)` commit has been made but not tagged or pushed. Undo it with
  `git reset --hard HEAD~1`, make your signing key available, and run again.
- **The publish job failed partway.** Nothing is public yet; at most a draft
  exists. Re-run the job: it takes over the draft left behind rather than
  failing on it.
- **A build failed.** Nothing is public yet. If it was a flake, re-run the
  failed jobs of the tag's workflow run. If the fix needs a new commit, the tag
  points at broken code: delete it (`git push --delete origin vX.Y.Z` and
  `git tag -d vX.Y.Z`), fix, and cut the next patch version. The skipped
  version number was never published, so nobody sees the gap. Before cutting
  it, move the dead version's entries back under the top heading and delete
  its heading and compare-link line — those entries still have not shipped.
- **Rehearsing the build.** Running the workflow manually (Actions → Release →
  Run workflow) builds every target and uploads the artifacts, but never
  creates a release.
