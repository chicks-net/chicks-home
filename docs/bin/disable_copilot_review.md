# disable_copilot_review

Turn off Copilot code review for the repo in the current directory by
flipping `copilot-review` to `false` in its `.repo.toml`.

## Synopsis

```bash
disable_copilot_review [-n] [-h]
```

## Description

`disable_copilot_review` does the per-repository part of
[chicks-projects#173](https://github.com/chicks-net/chicks-projects/issues/173):
changing `copilot-review = true` to `copilot-review = false` under `[flags]`
in `.repo.toml`. Run it from the root of the repository that needs the
change; it refuses to guess which repo you meant.

The script:

1. Checks for a `.repo.toml` in the current directory and stops if there is
    none - it never walks up through parent directories looking for one.
2. Reads `flags.copilot-review`, counting only the `[flags]` table, and
    leaves comment lines alone.
3. If the flag is `true`, rewrites that one line to `false` in a temp file,
    checks that nothing else in the file changed, then replaces the original.
4. Regenerates `.just/repo-toml.sh` when it still says Copilot review is on
    (see below).

A flag that is already off, or was never set, is fine too: the script says so
and leaves `.repo.toml` alone, so it is safe to run twice.

## Why regenerate `.just/repo-toml.sh`

`just pr` does not read the flag from `.repo.toml`. It reads
`FLAG_COPILOT_REVIEW` from `.just/repo-toml.sh`, which
`just repo_toml_generate` builds out of `.repo.toml`. A stale copy keeps
`just pr` waiting on Copilot after the flag is off, so when the file exists and
still says on, the script runs `just repo_toml_generate` to bring it back in
step.

That also catches a flag flipped by hand without a follow-up regeneration: the
`.repo.toml` side has nothing left to do, but the generated file does. When
`git` tracks `.just/repo-toml.sh`, the script reminds you to add it to the
commit along with `.repo.toml`.

## Requirements

- `bash` 3.2 or newer, so the version macOS ships works

Regenerating `.just/repo-toml.sh` also takes:

- `just`, and a `justfile` with a `repo_toml_generate` recipe in the same
  directory
- `cue` and `jq`, which that recipe needs

## Options

| Option | Description |
| --- | --- |
| `-n`, `--dry-run` | Show the change `diff`-style and what would be regenerated, but write nothing. |
| `-h`, `--help` | Print usage and exit. |

## Examples

```bash
# Preview, then do it, from the root of a repo
cd ~/LocalDocuments/git/macaw
disable_copilot_review -n
disable_copilot_review

# Preview every local clone at once (two directories repos-summary also
# walks; clones without a .repo.toml are skipped)
for d in ~/Documents/git/*/ ~/LocalDocuments/git/*/; do
  if [[ -f $d.repo.toml ]]; then
    (cd "$d" && disable_copilot_review -n)
  fi
done
```

A dry run in `chicks-home` prints a `diff`-style hunk. Trimmed down to its
changed lines, it looks like this:

```text
$ disable_copilot_review -n
Dry run - nothing would be written.
.repo.toml would change:
-copilot-review = true
+copilot-review = false
.just/repo-toml.sh would be regenerated with: just repo_toml_generate
```

## Notes

- The script refuses, and leaves the file alone, when `.repo.toml` sets the
  key more than once, gives it a value other than `true` or `false`, or
  defines it anywhere but a plain line in `[flags]`, such as a dotted key
  (`flags.copilot-review = true`) or an inline table. That file needs a
  person. The check for that is deliberately broad: any uncommented text
  with `copilot-review =` or `copilot-review:` in it counts, so a
  description string holding those words is refused as well.
- A `.repo.toml` that is a symlink is refused too. Editing through it could
  change a file outside the repository, so run the script from the directory
  that holds the real file instead.
- The script reads `.repo.toml` as plain one-key-per-line TOML, the way the
  template writes it. A value that runs across several lines can be
  misread, because a line of it that starts with `[` passes for a table
  header.
- Regenerating can change more than the flag. A committed
  `.just/repo-toml.sh` written by an older recipe comes back in the current
  recipe's format; in `chicks-home` that adds `FLAG_ASCIINEMA_RECORD` and
  changes the quoting.
- The exit status is 0 once Copilot review is off for the repo, 1 when
  `.repo.toml` could not be updated or `.just/repo-toml.sh` could not be
  regenerated, and 2 for a usage error. A failed regeneration keeps the
  `.repo.toml` change and prints why, and what to finish by hand.

## See Also

- [compliance-check.md](compliance-check.md) - another command that works on
  the current directory
- [repos-summary.md](repos-summary.md) - audit local `git` repos
- [rotate_claude_oauth_token.md](rotate_claude_oauth_token.md) - another
  script with a `-n` dry run
- [repo-toml.cue](../repo-toml.cue) - the schema `.repo.toml` is checked
  against
