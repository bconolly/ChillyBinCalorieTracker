#!/usr/bin/env bash
# Each case is a throwaway repository holding one file, checked by the real script.
set -euo pipefail
check="$(cd "$(dirname "$0")/.." && pwd)/check-no-remote-packages.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failed=0

repo() { dir=$(mktemp -d "$work/XXXXXX"); git -C "$dir" init -q; }

expect() { # expect <pass|fail> <case name>, run against $dir
  local got=pass
  bash "$check" "$dir" >"$work/log" 2>&1 || got=fail
  if [[ $got == "$1" ]]; then echo "ok   $2"; else echo "FAIL $2: wanted $1, got $got"; cat "$work/log"; failed=1; fi
}

case_of() { # case_of <pass|fail> <name> <file> <content>
  repo
  mkdir -p "$dir/$(dirname "$3")"
  printf '%b\n' "$4" >"$dir/$3"
  expect "$1" "$2"
}

case_of pass "local path package" Package.swift 'dependencies: [.package(path: "../Domain")]'
case_of pass "named local path package over lines" Package.swift '.package(\n  name: "Domain",\n  path: "../Domain")'
case_of pass "product of a package" Package.swift '.package(path: "../D"), .product(name: "A", package: "D")'
case_of fail "url package" Package.swift '.package(url: "https://example.com/a.git", from: "1.0.0")'
case_of fail "url with odd spacing and newlines" Domain/Package.swift '. package (\n\n   url\n   : "https://example.com/a.git", exact: "1.0.0")'
case_of fail "registry package by id" Package.swift '.package(id: "scope.name", from: "1.0.0")'
case_of fail "escaped identifiers" Package.swift '.`package`(`url`: "https://example.com/a.git", branch: "main")'
case_of fail "comment before the label" Package.swift '.package(/* x */ url: "https://example.com/a.git", from: "1.0.0")'
case_of fail "package function taken as a value" Package.swift 'let add = Package.Dependency.package'
case_of fail "remote binary target" Package.swift '.binaryTarget(name: "A", url: "https://example.com/a.zip", checksum: "0")'
case_of fail "version specific manifest" Package@swift-6.swift '.package(url: "https://example.com/a.git", from: "1.0.0")'
case_of pass "resolved file with no pins" Package.resolved '{ "pins" : [ ], "version" : 3 }'
case_of fail "resolved file with a pin" App/A.xcodeproj/Package.resolved '{ "pins" : [ { "identity" : "a", "location" : "https://example.com/a.git" } ] }'
case_of fail "old resolved format" Package.resolved '{ "object": { "pins": [ { "repositoryURL": "https://example.com/a.git" } ] } }'
case_of pass "local package in the project" App/A.xcodeproj/project.pbxproj 'isa = XCLocalSwiftPackageReference; relativePath = ../Domain;'
case_of fail "remote package in the project" App/A.xcodeproj/project.pbxproj 'isa = XCRemoteSwiftPackageReference;'
case_of fail "repository URL in the project" App/A.xcodeproj/project.pbxproj 'repositoryURL = "https://example.com/a.git";'

repo
ln -s nowhere "$dir/Package.swift"
expect fail "file that cannot be read"

repo
expect fail "nothing to check"

dir="$work/plain"
mkdir "$dir"
echo '.package(path: "../D")' >"$dir/Package.swift"
GIT_CEILING_DIRECTORIES="$work" expect fail "not a git repository"

exit "$failed"
