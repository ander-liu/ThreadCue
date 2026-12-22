#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/cache
swiftc -module-cache-path .build/cache Sources/{Session,Brief,ChildOutput,Remote,Brand,Card}.swift Assets/Artwork.swift -o .build/artwork
.build/artwork
