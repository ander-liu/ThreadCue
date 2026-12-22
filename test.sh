#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/layout
common=(-module-cache-path .build/cache Sources/Session.swift Sources/Brief.swift Sources/ChildOutput.swift Sources/Remote.swift)
swiftc "${common[@]}" Tests/SessionTests.swift -o .build/tests
.build/tests
python3 -B Tests/RemoteTests.py
swiftc -parse-as-library "${common[@]}" Sources/Brand.swift Sources/Card.swift Tests/Layout.swift -o .build/layout/test
.build/layout/test
swiftc "${common[@]}" Tests/BriefTests.swift -o .build/brief-tests
.build/brief-tests
