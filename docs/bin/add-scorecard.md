# add-scorecard

Add the OpenSSF Scorecard supply-chain security workflow and a `README` badge
to a `git` repository.

## Synopsis

```bash
add-scorecard [-n|--dry-run] [-h|--help] <repo-path>
```

## Description

`add-scorecard` bootstraps supply-chain security scanning into a `git`
repository by downloading `.github/workflows/scorecards.yml` from
[`fini-net/template-repo`](https://github.com/fini-net/template-repo) and
inserting the OpenSSF Scorecard badge line into `README.md`.

Pulling the workflow from template-repo means new repos get whatever action
pins Renovate has most recently bumped there, rather than a copy frozen inside
this script. An existing `scorecards.yml` is left alone.

It uses the `gh` CLI to resolve the repository slug from the local checkout and
to fetch the workflow, then patches the `README`. On completion it prints the
next-step `git` commands you'll want to run.

## Arguments

| Argument | Description |
| --- | --- |
| `repo-path` | Path to the local `git` repository to modify. Required. |
| `-n`, `--dry-run` | Preview the changes without writing anything. |
| `-h`, `--help` | Print usage and exit. |

## Environment

| Variable | Default | Description |
| --- | --- | --- |
| `SCORECARD_TEMPLATE_REPO` | `fini-net/template-repo` | Repository to fetch the workflow from. |
| `SCORECARD_TEMPLATE_REF` | `main` | Branch, tag, or commit to fetch it at. |

## Examples

```bash
# Preview what would change
add-scorecard --dry-run ./my-repo

# Apply the workflow + badge
add-scorecard ./my-repo

# Pin the workflow to a specific template-repo release
SCORECARD_TEMPLATE_REF=v2.3 add-scorecard ./my-repo
```

## See Also

- [renovate-summary.md](renovate-summary.md) - report dependency updates
- [repos-summary.md](repos-summary.md) - audit local repos
