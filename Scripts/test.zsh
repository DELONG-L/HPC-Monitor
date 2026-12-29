#!/bin/zsh
set -eu
cd "${0:a:h:h}"
mkdir -p .build
/usr/bin/python3 -I -B Tests/test_collector.py -v
swiftc -swift-version 5 -target arm64-apple-macos14 Sources/{NeonView,Data,Monitor,Mark,Language}.swift Tests/States.swift -o .build/states
cd .build
./states
