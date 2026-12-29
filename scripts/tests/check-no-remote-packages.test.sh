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
  local file
  printf -v file '%b' "$3"
  # A clean manifest beside it, so a file that is skipped cannot fail a case as "nothing to check".
  mkdir -p "$dir/clean" "$dir/$(dirname "$file")"
  echo '// clean' >"$dir/clean/Package.swift"
  printf '%b\n' "$4" >"$dir/$file"
  expect "$1" "$2"
}

header='// !$*UTF8*$!\n'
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
case_of pass "local package in the project" App/A.xcodeproj/project.pbxproj "$header"'isa = XCLocalSwiftPackageReference; relativePath = ../Domain;'
case_of fail "remote package in the project" App/A.xcodeproj/project.pbxproj "$header"'isa = XCRemoteSwiftPackageReference;'
case_of fail "repository URL in the project" App/A.xcodeproj/project.pbxproj "$header"'repositoryURL = "https://example.com/a.git";'

case_of fail "comment between the dot and the name" Package.swift './* x */package(id: "a.b", from: "1.0.0")'
case_of fail "comment before the colon" Package.swift '.binaryTarget(name: "A", url /* x */ : "https://example.com/a.zip", checksum: "0")'
case_of fail "binary target taken as a value" Package.swift 'let f: (String, String, String) -> Target = Target.binaryTarget\nf("A", "https://example.com/a.zip", "0")'
case_of fail "package function before a colon" Package.swift 'let add = c ? Package.Dependency.package : other'
case_of fail "package label outside a product" Package.swift 'f(package: "a.b")'
case_of fail "code inside a product name" Package.swift '.product(name: "\\(Package.Dependency.package)", package: "D")'
case_of pass "the manifest's own declaration" Package.swift 'let package = Package(name: "D", dependencies: [.package(path: "../D")])'
case_of fail "lower case manifest name" package.swift '.package(url: "https://example.com/a.git", from: "1.0.0")'
case_of fail "upper case resolved name" PACKAGE.RESOLVED '{ "pins" : [ { "identity" : "a" } ] }'
case_of fail "upper case project name" App/A.xcodeproj/Project.PBXPROJ "$header"'isa = XCRemoteSwiftPackageReference;'
case_of fail "project without Xcode's header" App/A.xcodeproj/project.pbxproj '<?xml version="1.0"?><plist/>'
case_of fail "unicode escape in the project" App/A.xcodeproj/project.pbxproj "$header"'isa = "XC\\U0052emoteSwiftPackageReference";'
case_of fail "octal escape in the project" App/A.xcodeproj/project.pbxproj "$header"'isa = "XC\\122emoteSwiftPackageReference";'
case_of fail "needless escape in the project" App/A.xcodeproj/project.pbxproj "$header"'isa = "XC\\RemoteSwiftPackageReference";'
case_of pass "ordinary escapes in the project" App/A.xcodeproj/project.pbxproj "$header"'shellScript = "echo \\"a\\"\\n\\\\t";'

# Strings that look like the two halves of a product can have code between them.
top='let u = "https://example.com/a.git"\nlet v: Version = "1.0.0"\n'
end='\nlet package = Package(name: "A", dependencies: [d], targets: [.target(name: "A")])'
case_of fail "dependency between product-shaped strings" Package.swift "$top"'let a = ".product(name:"; let d = Package.Dependency.package(url: u, from: v); let b = ", package:"; let c = ""'"$end"
case_of fail "dependency between product-shaped strings over lines" Package.swift "$top"'let a = ".product(name: "\nlet d =\nPackage.Dependency.package(url: u, branch: "main")\nlet b = ", package: "\nlet c = "x"'"$end"
case_of fail "dependency on its own line between product-shaped strings" Package.swift "$top"'let a = ".product(name: "\nlet d =\nPackage.Dependency.package(url: u, from: v)\nlet b = ", package: "\nlet c = "x"'"$end"
case_of fail "binary target between product-shaped strings" Package.swift 'let a = ".product(name: "; let t = Target.binaryTarget; let b = ", package: "; let c = ""'
case_of fail "function between product-shaped strings" Package.swift 'let a = ".product(name:"; let f = Package.Dependency.package; let b = ", package:"; let c = ""'
case_of fail "hyphen in a product word" Package.swift '.product(name: "A", package: "a-b")'
case_of fail "dot in a path package name" Package.swift '.package(name: "a.b", path: "../D")'
case_of pass "product on its own" Package.swift '.product(\n  name: "A_1",\n  package: "D_2")'
case_of fail "look-alike letter in a manifest name" "P\xd0\xb0ckage.swift" '// nothing'
case_of fail "long s in a manifest extension" "Package.\xc5\xbfwift" '// nothing'
case_of fail "Kelvin sign in a manifest name" "Pac\xe2\x84\xaaage.swift" '// nothing'
case_of fail "non-ASCII resolved file" "D/Packag\xc3\xa9.RESOLVED" '{ "pins" : [ ] }'
case_of fail "non-ASCII project file" "A.xcodeproj/proj\xc3\xa9ct.pbxproj" "$header"
case_of pass "non-ASCII name of another kind" "caf\xc3\xa9.md" 'x'

# A function named without its bracket on the same line is a value, and can be the remote overload.
value='let f: (String?, String, Package.Dependency.Requirement) -> Package.Dependency = Package.Dependency.package'
call='\nlet d = f(nil, "https://" + "example.com/a.git", .branch("main"))'
case_of fail "function value, then a local-looking line" Package.swift "$value"'\n(path: "x", 1)'"$call"
case_of fail "function value, comment then line" Package.swift "$value"' // x\n(path: "x", 1)'"$call"
case_of fail "function value, carriage return" Package.swift "$value"'\r(path: "x", 1)'"$call"
# A manifest is a program: one that can reach the system can write its own description.
case_of pass "the manifest's own import" Package.swift 'import PackageDescription\n_ = 1'
case_of fail "import of another module" Package.swift 'import PackageDescription\nimport Foundation'
case_of fail "import with an attribute, over lines" Package.swift '@preconcurrency import\n  Glibc'
case_of fail "import of one declaration" Package.swift 'import struct Foundation.Data'
case_of fail "C function named without an import" Package.swift '@_silgen_name("write") func w(_ f: Int32, _ p: UnsafePointer<UInt8>, _ n: Int) -> Int'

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
