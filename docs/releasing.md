# Releasing

Every Ion package has the same version, in `Directory.Build.props`, and is published to nuget.org together by the
**Create Release** workflow (`.github/workflows/create-release.yml`). It only runs when someone starts it.

## Make a release

1. On GitHub, open Actions, Create Release, Run workflow, on `main`. Leave **Dry run** on. This runs every test, packs, and
   makes games from the packages, but publishes nothing. The packages are attached to the run as `release`.
2. Run it again with **Dry run** off.
3. If the run ends with a pull request named `chore(release): <version>`, merge it. It carries the new version and changelog
   to `main`, and the next release refuses to start without it.

A published version cannot be deleted or replaced, only unlisted.

The options:

| Option | Meaning |
|---|---|
| Dry run | On by default. Publishes nothing. |
| Prerelease | On by default. `0.3.0-preview.1`, then `0.3.0-preview.2`, and so on. Turn it off for `0.3.0`. |
| Version | Empty works out the version from the conventional commits since the last release: `feat` raises the minor version, `fix` the patch. Fill it in to choose another one; with Prerelease on it needs a suffix, like `0.4.0-preview.1`. |

Versionize counts `feat`, not `feature`, as a minor change, but the pull request title check only accepts `feature`. When a pull
request adds a feature, change the squash commit title to `feat: ...` while merging, or fill in Version.

If the publish job stops partway, use **Re-run failed jobs** on the same run. It uses the same packages and skips what is
already published. A new run refuses to start then, because the version's tag is already pushed.

`CHANGELOG.md` gets a section made from the commit titles. Notes written by hand stay under its Unreleased heading, so rename
that heading in a pull request before a stable release.

## Setup, once

- A nuget.org account with a trusted publishing policy: owner `jimbuck`, repository `Ion`, workflow file
  `create-release.yml`, no environment. There is no API key to store. Renaming the workflow file breaks the policy.
- The repository variable `NUGET_USER`: the nuget.org username (not the email address).

## Add a package

Add the project to `Ion.sln`, set `<IsPackable>true</IsPackable>` and a `<Description>` in it, and add its id to
`build/packages.txt`. Nothing packs otherwise. The rest of the metadata is in `Directory.Build.props`. A source generator ships inside the package it
belongs to, under `analyzers/dotnet/cs`, and in that package only: a generator that arrives twice breaks every game's build.

The engine's package id is `IonEngine`, because an unrelated package has the id `Ion`. Its assembly and namespace are `Ion`.

## Check the packages

```sh
pwsh build/check-packages.ps1 -Pack
```

This packs into `artifacts/packages`, checks the packages, installs the templates and the `ion` tool into a temporary folder,
and builds and tests a game from each template using only the packages. The Packages workflow runs it on every pull request.
`npm run check:packages` does the same.
