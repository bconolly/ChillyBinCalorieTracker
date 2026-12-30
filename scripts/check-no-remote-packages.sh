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

  # A manifest here only has to be plain data, so words and signs are refused, in comments and
  # strings too, rather than Swift being read well enough to skip them. Returns why, or nothing.
  sub manifest_fault {
    my ($text) = @_;
    my $word = qr/"[A-Za-z0-9_]+"/;
    # The two lines that may bind a name, each written in full at the start of a line, once.
    my $declaration = qr/^let package = Package\(/m;
    my $settings = qr/^let strict: \[SwiftSetting\] = \[\.treatAllWarnings\(as: \.error\)\]$/m;
    my @rules = (
      [qr/\b(url|binaryTarget)\b/, "names a remote source"],
      [qr{://|git\@}, "holds an address"],
      [qr/\b(func|extension|typealias|var|static|class|struct|enum|actor|protocol|macro|operator|init|subscript)\b/,
        "declares more than data"],
      # Without braces there are no bodies or closures, and so no control flow worth the name.
      [qr/[{}#\@\\]/, "holds a brace, backslash, # or \@"],
      # A manifest that reaches the system can write its own description, with no word to refuse.
      [qr/\b_\w/, "uses an underscored name, which can bind a C function"],
      [qr/\bimport\b(?!\s+PackageDescription\b)/, "imports another module"],
    );
    for my $rule (@rules) {
      return $rule->[1] if $text =~ $rule->[0];
    }
    my @lets = $text =~ /\blet\b/g;
    my @declared = $text =~ /$declaration/g;
    my @settings = $text =~ /$settings/g;
    return "has a let other than the package declaration" if @declared > 1 || @settings > 1 || @lets > @declared + @settings;
    while ($text =~ /\bpackage\b/g) {
      my ($from, $to) = ($-[0], $+[0]);
      my ($before, $after) = (substr($text, 0, $from), substr($text, $to));
      # The bracket is on the same line, or Swift takes the name as a value, of any overload.
      my $local = $after =~ /\A[ \t]*\(\s*(name\s*:\s*$word\s*,\s*)?path\s*:/;
      my $declared = $before =~ /(\A|\n)let \z/ && $after =~ /\A = Package\(/;
      # Names are plain, so that a look-alike string cannot have code inside it.
      my $product = $before =~ /\.\s*product\s*\(\s*name\s*:\s*$word\s*,\s*\z/
        && $after =~ /\A\s*:\s*$word\s*\)/;
      return "uses \"package\" for more than a local dependency" unless $local || $declared || $product;
    }
    return;
  }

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
    my $why;
    if ($kind eq "manifest") {
      $why = manifest_fault($text);
    } else {
      my $remote;
      if ($kind eq "resolved") {
        $remote = $text !~ /"pins"\s*:\s*\[\s*\]/ || $text =~ /repositoryURL/;
      } else {
        # Only the format Xcode writes is read, with no escape that could spell a name another way.
        (my $plain = $text) =~ s/\\["\\nt]//g;
        $remote = index($text, q{// !$*UTF8*$!}) != 0 || $plain =~ /\\/
          || $text =~ /XCRemoteSwiftPackageReference|repositoryURL/;
      }
      $why = "remote package, or a form that could hide one" if $remote;
    }
    if ($why) { print "$why  $file\n"; $status ||= 1 }
  }
  if (!$checked && !$status) { print "no package or project files to check\n"; $status = 2 }
  print "$checked package and project files checked, none remote\n" unless $status;
  exit $status;
' "$root" "$list"
