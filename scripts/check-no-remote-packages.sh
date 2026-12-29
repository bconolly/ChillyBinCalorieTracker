#!/usr/bin/env bash
# Usage: check-no-remote-packages.sh [repository root]
# The app has no third-party packages, and the CI dependency check cannot read Swift ones, so any
# remote package fails here, and so does any form that could hide one.
# This is a guard, not proof: a manifest is a program, so a change to one still needs reading.
# Exit 0: none. Exit 1: refused a file. Exit 2: could not check.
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
    # A volume that ignores case also folds some non-ASCII letters to ASCII ones.
    if ($base =~ /[^\x00-\x7F]/) {
      utf8::decode(my $name = $base);
      if ($name =~ /\.(swift|resolved|pbxproj)\z/i) { print "non-ASCII file name  $file\n"; $status ||= 1; next }
    }
    # macOS volumes usually ignore case, so Xcode and SwiftPM find these however they are spelt.
    my $kind = $base =~ /\APackage(\@swift-[0-9.]+)?\.swift\z/i ? "manifest"
      : $base =~ /\APackage\.resolved\z/i ? "resolved"
      : $base =~ /\.pbxproj\z/i ? "project" : next;
    my $text;
    if (open my $handle, "<", "$root/$file") { $text = <$handle> }
    if (!defined $text) { print "cannot read  $file\n"; $status = 2; next }
    $checked++;
    my $remote;
    if ($kind eq "manifest") {
      # Words are refused, comments and strings included, because reading Swift well enough to skip
      # them is not worth it. Nothing is cut from the text, so nothing can hide in a cut part. The
      # only uses of the word "package" let through are the declaration of the manifest itself, a
      # call for a local dependency and a product of one. Names there are plain, so that a
      # look-alike string cannot have code inside it.
      my $word = qr/"[A-Za-z0-9_]+"/;
      # A manifest that reaches the system can write its own description, with no word to refuse. So
      # no other module is imported, and no underscored name, which can bind a C function, is used.
      $remote = $text =~ /\b(url|binaryTarget)\b|\b_\w/
        || $text =~ /\bimport\b(?!\s+PackageDescription\b)/;
      while (!$remote && $text =~ /\bpackage\b/g) {
        my ($from, $to) = ($-[0], $+[0]);
        my ($before, $after) = (substr($text, 0, $from), substr($text, $to));
        # The bracket is on the same line, or Swift takes the name as a value, of any overload.
        my $local = $after =~ /\A[ \t]*\(\s*(name\s*:\s*$word\s*,\s*)?path\s*:/;
        my $declared = $before =~ /\blet\s+\z/ && $after =~ /\A\s*=/;
        my $product = $before =~ /\.\s*product\s*\(\s*name\s*:\s*$word\s*,\s*\z/
          && $after =~ /\A\s*:\s*$word\s*\)/;
        $remote = !($local || $declared || $product);
      }
    } elsif ($kind eq "resolved") {
      $remote = $text !~ /"pins"\s*:\s*\[\s*\]/ || $text =~ /repositoryURL/;
    } else {
      # Only the format Xcode writes is read, with no escape that could spell a name another way.
      (my $plain = $text) =~ s/\\["\\nt]//g;
      $remote = index($text, q{// !$*UTF8*$!}) != 0 || $plain =~ /\\/
        || $text =~ /XCRemoteSwiftPackageReference|repositoryURL/;
    }
    if ($remote) { print "remote package, or a form that could hide one  $file\n"; $status ||= 1 }
  }
  if (!$checked && !$status) { print "no package or project files to check\n"; $status = 2 }
  print "$checked package and project files checked, none remote\n" unless $status;
  exit $status;
' "$root" "$list"
