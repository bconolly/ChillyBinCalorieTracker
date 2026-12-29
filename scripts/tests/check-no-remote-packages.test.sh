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

# A comparison written after a comment ending in "let" once passed as the declaration.
bypass() { # bypass <Swift expression for the address>
  echo 'import PackageDescription\ntypealias F = (String?, String, Package.Dependency.Requirement) -> Package.Dependency\nfunc == (f: F, u: String) -> Package.Dependency { f(nil, u, .branch("main")) }\nextension Package.Dependency {\n  static var d: Package.Dependency {\n    ( // let\n      package == '"$1"')\n  }\n}\nlet package = Package(name: "A", dependencies: [.d], targets: [.target(name: "A")])'
}
case_of fail "comparison passing as the declaration" Package.swift "$(bypass '"https://example.com/a.git"')"
case_of fail "the same with the address in pieces" Package.swift "$(bypass '"https:" + "/" + "/example.com/a.git"')"
case_of fail "comment ending in let, then a comparison" Package.swift '( // let\n  package == x)'
case_of fail "declaration not at the start of a line" Package.swift '  let package = Package(name: "D")'
case_of fail "declaration over two lines" Package.swift 'let package =\n  Package(name: "D")'
case_of fail "declaration of something else" Package.swift 'let package = other'
case_of fail "declaration twice" Package.swift 'let package = Package(name: "D")\nlet package = Package(name: "E")'
case_of fail "a second let" Package.swift 'let other = "x"\nlet package = Package(name: "D")'
# A manifest here is plain data, so nothing that declares or runs code is needed.
for word in func extension typealias var static class struct enum actor protocol macro operator init subscript; do
  case_of fail "declaration word $word" Package.swift "$word x"
done
case_of fail "directive" Package.swift '#if os(Linux)'
case_of fail "raw string" Package.swift 'name: #"D"#'
case_of fail "attribute" Package.swift '@frozen x'
case_of fail "opening brace" Package.swift '[1].map {'
case_of fail "closing brace" Package.swift '}'
case_of fail "escape or key path" Package.swift 'name: "https:\\u{2F}\\u{2F}example.com"'
case_of fail "address in a comment" Package.swift '// see https://example.com'
case_of fail "address of a git user" Package.swift 'name: "git@example.com:a.git"'
# Each of these fails on the word "package" alone.
case_of fail "function value before a local-looking line" Package.swift 'f(Package.Dependency.package\n(path: "x"))'
case_of fail "function value between product-shaped strings" Package.swift '".product(name:"; Package.Dependency.package; ", package:"'
case_of pass "plain manifest with local packages" FamilyCloud/Package.swift '// swift-tools-version: 6.4\nimport PackageDescription\n\nlet strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]\n\nlet package = Package(\n  name: "FamilyCloud",\n  dependencies: [.package(path: "../Domain")],\n  targets: [\n    .target(\n      name: "FamilyCloud",\n      dependencies: [.product(name: "FamilySharing", package: "Domain")],\n      swiftSettings: strict)\n  ]\n)'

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
