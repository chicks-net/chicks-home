#!/usr/bin/perl -w

# Offline regression tests for bin/add-scorecard. Run with prove t/add-scorecard.t.

use strict;
use warnings;
use Fcntl qw(S_IMODE);
use File::stat qw(stat);
use File::Temp qw(tempdir);
use FindBin;
use IPC::Open3 qw(open3);
use POSIX qw(WIFEXITED WEXITSTATUS WTERMSIG);
use Test::More;

my $SCRIPT   = "$FindBin::Bin/../bin/add-scorecard";
my $TMP_ROOT = tempdir( CLEANUP => 1 );
my $MOCK_BIN = "$TMP_ROOT/mockbin";
my $SLUG     = 'example-org/example-repo';
my $BADGE    = badge_for($SLUG);
my $WORKFLOW = "name: Scorecards\non: push\njobs:\n  analysis:\n    runs-on: ubuntu-latest\n";

mkdir $MOCK_BIN or die "mkdir $MOCK_BIN: $!";
local $ENV{MOCK_SLUG}     = $SLUG;
local $ENV{MOCK_WORKFLOW} = $WORKFLOW;

sub badge_for {
	my ($slug) = @_;
	return "[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/$slug/badge)]"
		. "(https://scorecard.dev/viewer/?uri=github.com/$slug)";
}

sub write_file {
	my ( $path, $content ) = @_;
	open my $fh, '>', $path or die "open > $path: $!";
	print {$fh} $content or die "write $path: $!";
	close $fh or die "close $path: $!";
	return;
}

sub read_file {
	my ($path) = @_;
	open my $fh, '<', $path or die "open < $path: $!";
	local $/;
	my $content = <$fh>;
	close $fh or die "close $path: $!";
	return $content // q{};
}

sub file_mode {
	my ($path) = @_;
	my $info = stat $path or die "stat $path: $!";
	return S_IMODE( $info->mode );
}

sub make_repo {
	my ( $name, $readme_content ) = @_;
	my $dir = "$TMP_ROOT/$name";
	mkdir $dir or die "mkdir $dir: $!";
	mkdir "$dir/.git" or die "mkdir $dir/.git: $!";
	if ( defined $readme_content ) {
		write_file( "$dir/README.md", $readme_content );
		chmod oct('0640'), "$dir/README.md" or die "chmod $dir/README.md: $!";
	}
	return $dir;
}

sub run_add_scorecard {
	my (@args) = @_;
	local $ENV{PATH} = "${MOCK_BIN}:$ENV{PATH}";

	# Merge stderr into stdout so a full second pipe cannot block the child.
	my $pid = open3( my $in, my $out, undef, $SCRIPT, @args );
	close $in or die "close stdin: $!";
	local $/;
	my $output = <$out>;
	close $out or die "close stdout: $!";
	waitpid( $pid, 0 ) == $pid or die "waitpid $pid: $!";
	my $status = ${^CHILD_ERROR_NATIVE};
	die 'add-scorecard killed by signal ' . WTERMSIG($status) unless WIFEXITED($status);
	return ( WEXITSTATUS($status), $output // q{} );
}

sub list_temp_leftovers {
	my ($dir) = @_;
	opendir my $dh, $dir or die "opendir $dir: $!";
	my @leftovers = grep { /^\.(?:README\.md|scorecards)\.tmp\./ } readdir $dh;
	closedir $dh or die "closedir $dir: $!";
	return @leftovers;
}

write_file( "$MOCK_BIN/gh", <<'END_GH' );
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "repo" && "${2:-}" == "view" ]]; then
	printf '%s\n' "$MOCK_SLUG"
elif [[ "${1:-}" == "api" ]]; then
	printf '%s' "$MOCK_WORKFLOW"
else
	echo "unexpected mock gh invocation: $*" >&2
	exit 1
fi
END_GH
chmod oct('0755'), "$MOCK_BIN/gh" or die "chmod gh: $!";

# A later badge takes precedence over the heading. Check both files on a rerun.
{
	my $badges   = "[![CI](ci.svg)](ci)\n![Build](build.svg)\n";
	my $repo     = make_repo( 'existing-badge', "# Example\n\nIntro\n\n$badges\nBody\n" );
	my $expected = "# Example\n\nIntro\n\n$BADGE\n$badges\nBody\n";
	my $workflow = "$repo/.github/workflows/scorecards.yml";
	my ( $rc, $out ) = run_add_scorecard($repo);
	is( $rc, 0, 'existing badge: exits 0' );
	like( $out, qr/Added Scorecard badge to README\.md/, 'reports badge added' );
	is( read_file($workflow), $WORKFLOW, 'installs the workflow from the template' );
	is( file_mode($workflow), oct('0644'), 'workflow mode is 0644' );
	is( read_file("$repo/README.md"), $expected, 'inserts before the first linked badge' );
	is( file_mode("$repo/README.md"), oct('0640'), 'preserves non-default README mode' );
	is_deeply( [ list_temp_leftovers($repo) ], [], 'no README temp files' );
	is_deeply( [ list_temp_leftovers("$repo/.github/workflows") ], [], 'no workflow temp files' );

	local $ENV{MOCK_WORKFLOW} = "unexpected download\n";
	my ( $rc2, $out2 ) = run_add_scorecard($repo);
	is( $rc2, 0, 'rerun: exits 0' );
	like( $out2, qr/Scorecards workflow already exists/, 'rerun: skips existing workflow' );
	like( $out2, qr/Scorecard badge already exists/,     'rerun: skips existing badge' );
	is( read_file("$repo/README.md"), $expected, 'rerun: README unchanged' );
	is( read_file($workflow), $WORKFLOW, 'rerun: workflow unchanged' );
}

# Compare the whole file, including the final LF added by awk to unterminated input.
my $other = badge_for("$SLUG-more");
for my $case (
	[ 'image-badge',        "Intro\n![Build](ci.svg)\n",      "Intro\n$BADGE\n![Build](ci.svg)\n" ],
	[ 'heading-and-blank',  "# Example\n\nBody\n",            "# Example\n\n$BADGE\nBody\n" ],
	[ 'heading-only',       "# Example\n",                    "# Example\n\n$BADGE\n" ],
	[ 'heading-without-lf', "# Example",                      "# Example\n\n$BADGE\n" ],
	[ 'body-without-blank', "# Example\nFirst\nSecond\n",     "# Example\n\n$BADGE\nFirst\nSecond\n" ],
	[ 'body-without-lf',    "# Example\n\nBody",              "# Example\n\n$BADGE\nBody\n" ],
	[ 'no-heading',         "First\nSecond\n",                "$BADGE\nFirst\nSecond\n" ],
	[ 'empty',              q{},                              "$BADGE\n" ],
	[ 'similar-repo',       "$other\n",                       "$BADGE\n$other\n" ],
) {
	my ( $name, $before, $after ) = @{$case};
	my $repo = make_repo( $name, $before );
	my ($rc) = run_add_scorecard($repo);
	is( $rc, 0, "$name: exits 0" );
	is( read_file("$repo/README.md"), $after, "$name: inserts the badge without moving the text" );
}

# Exercise shell quoting and literal handling by awk and grep with a synthetic slug.
{
	local $ENV{MOCK_SLUG} = q{org/a&b=\t[$]};
	my $repo     = make_repo( "path=with spaces & [*]\n", "Body\n" );
	my $expected = badge_for( $ENV{MOCK_SLUG} ) . "\nBody\n";
	for my $run ( 1 .. 2 ) {
		my ($rc) = run_add_scorecard($repo);
		is( $rc, 0, "special path and badge: run $run exits 0" );
		is( read_file("$repo/README.md"), $expected, "special path and badge: one exact copy after run $run" );
	}
}

{
	my $repo = make_repo('no-readme');
	my ( $rc, $out ) = run_add_scorecard($repo);
	is( $rc, 0, 'missing README: exits 0' );
	like( $out, qr/No README\.md found/, 'missing README: warns cleanly' );
	ok( -f "$repo/.github/workflows/scorecards.yml", 'missing README: still creates workflow' );
	ok( !-e "$repo/README.md", 'missing README: does not create one' );
}

{
	my $repo = make_repo('linked-readme');
	write_file( "$repo/intro.md", "Body\n" );
	symlink 'intro.md', "$repo/README.md" or die "symlink README.md: $!";
	my ( $rc, $out ) = run_add_scorecard($repo);
	isnt( $rc, 0, 'linked README: refuses to replace link' );
	like( $out, qr/symbolic link/, 'linked README: explains why the edit failed' );
	ok( -l "$repo/README.md", 'linked README: keeps the link' );
	is( read_file("$repo/README.md"), "Body\n", 'linked README: leaves target unchanged' );
}

{
	my $initial = "# Example\n\nBody\n";
	my $repo    = make_repo( 'dry-run', $initial );
	my ( $rc, $out ) = run_add_scorecard( '--dry-run', $repo );
	is( $rc, 0, 'dry-run: exits 0' );
	like( $out, qr/\[DRY RUN\]/, 'dry-run: prints dry-run notice' );
	ok( !-e "$repo/.github", 'dry-run: does not create workflow directory' );
	is( read_file("$repo/README.md"), $initial, 'dry-run: leaves README unchanged' );
}

{
	local $ENV{MOCK_WORKFLOW} = "incomplete workflow\n";
	my $repo = make_repo( 'invalid-workflow', "Body\n" );
	my ($rc) = run_add_scorecard($repo);
	isnt( $rc, 0, 'invalid workflow: exits nonzero' );
	ok( !-e "$repo/.github/workflows/scorecards.yml", 'invalid workflow: does not install file' );
	is( read_file("$repo/README.md"), "Body\n", 'invalid workflow: leaves README unchanged' );
	is_deeply( [ list_temp_leftovers("$repo/.github/workflows") ], [], 'EXIT removes partial workflow' );
}

# Install the workflow fixture first so each failure occurs during the README edit.
{
	my $repo = make_repo( 'readme-failures', "# Example\n" );
	mkdir "$repo/.github" or die "mkdir .github: $!";
	mkdir "$repo/.github/workflows" or die "mkdir workflows: $!";
	write_file( "$repo/.github/workflows/scorecards.yml", $WORKFLOW );
	for my $case (
		[ 'grep',   'exit 2',                1 ],
		[ 'mktemp', 'exit 75',               75 ],
		[ 'cp',     'exit 74',               74 ],
		[ 'awk',    "echo partial\nexit 42", 42 ],
		[ 'mv',     'exit 73',               73 ],
	) {
		my ( $tool, $body, $expected ) = @{$case};
		my $mock = "$MOCK_BIN/$tool";
		write_file( $mock, "#!/bin/bash\nset -euo pipefail\n$body\n" );
		chmod oct('0755'), $mock or die "chmod $mock: $!";
		my ( $rc, $out ) = run_add_scorecard($repo);
		unlink $mock or die "unlink $mock: $!";
		is( $rc, $expected, "$tool failure: exit status" );
		unlike( $out, qr/Added Scorecard badge/, "$tool failure: no success message" );
		is( read_file("$repo/README.md"), "# Example\n", "$tool failure: README unchanged" );
		is_deeply( [ list_temp_leftovers($repo) ], [], "$tool failure: no temp files" );
	}
}

done_testing();
