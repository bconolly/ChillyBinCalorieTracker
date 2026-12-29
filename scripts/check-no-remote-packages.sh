#!/usr/bin/env bash
# Usage: check-no-remote-packages.sh [repository root]
# The app has no third-party packages, and the CI dependency check cannot read Swift ones, so any
# remote package fails here. Exit 0: none. Exit 1: found one. Exit 2: could not check.
set -uo pipefail
root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
list=$(mktemp)
trap 'rm -f "$list"' EXIT
git -C "$root" ls-files -z --cached --others --exclude-standard >"$list" ||
  { echo "check-no-remote-packages: cannot list the files in $root" >&2; exit 2; }

perl -e '
  use strict; use warnings;
  my ($root, $list) = @ARGV;
  my ($checked, $status) = (0, 0);
  open my $in, "<", $list or exit 2;
  local $/ = "\0";
  my @files = <$in>;
  chomp @files;
  undef $/;
  for my $file (@files) {
    my ($base) = $file =~ m{([^/]*)\z};
    my $kind = $base =~ /\APackage(\@swift-[0-9.]+)?\.swift\z/ ? "manifest"
      : $base eq "Package.resolved" ? "resolved"
      : $base =~ /\.pbxproj\z/ ? "project" : next;
    my $text;
    if (open my $handle, "<", "$root/$file") { $text = <$handle> }
    if (!defined $text) { print "cannot read  $file\n"; $status = 2; next }
    $checked++;
    my $remote;
    if ($kind eq "manifest") {
      $text =~ tr/`//d;
      # Only the local forms are allowed, so a form not thought of here fails too.
      $remote = $text =~ /\burl\s*:/
        || $text =~ /\.\s*package\b(?!\s*:)(?!\s*\(\s*(name\s*:\s*"[^"]*"\s*,\s*)?path\s*:)/;
    } elsif ($kind eq "resolved") {
      $remote = $text !~ /"pins"\s*:\s*\[\s*\]/ || $text =~ /repositoryURL/;
    } else {
      $remote = $text =~ /XCRemoteSwiftPackageReference|repositoryURL/;
    }
    if ($remote) { print "remote package  $file\n"; $status ||= 1 }
  }
  if (!$checked && !$status) { print "no package or project files to check\n"; $status = 2 }
  print "$checked package and project files checked, none remote\n" unless $status;
  exit $status;
' "$root" "$list"
