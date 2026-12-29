# Machine-specific settings live in local.mk (git-ignored) or in the environment:
#   DEVELOPMENT_TEAM   10-character Apple Developer team ID (needed for `make sign`)
#   BUNDLE_ID_PREFIX   reverse-DNS prefix you own; the app is <prefix>, the driver <prefix>.driver
-include local.mk

# macOS keeps the old driver unless CFBundleVersion grows, so every build gets a new one.
# A driver's CFBundleVersion must be a kext version (at most 9999.99.99), so it is the number
# of seconds since 2026-12-27 00:00 UTC, split into decimal digits.
# ponytail: overflows 9999.99.99 in about 3 years; then move VERSION_EPOCH and raise MARKETING_VERSION.
VERSION_EPOCH = 1798329600
BUILD_NUMBER := $(shell s=$$(( $$(date +%s) - $(VERSION_EPOCH) )); echo $$(( s / 10000 )).$$(( s / 100 % 100 )).$$(( s % 100 )))
APP_NAME = RaikiriDriver.app
# Release, or AppStore for the Mac App Store's variant (see project.yml): `make sign CONFIGURATION=AppStore`.
CONFIGURATION ?= Release
APP = build/$(CONFIGURATION)/$(APP_NAME)
XCODEBUILD = xcodebuild -project Raikiri.xcodeproj -scheme RaikiriDriverApp -configuration $(CONFIGURATION) \
	-destination platform=macOS,arch=$(shell uname -m) \
	SYMROOT=$(CURDIR)/build CURRENT_PROJECT_VERSION=$(BUILD_NUMBER)

.PHONY: test lint format compdb probe icon project build sign install clean github-runner-start github-runner-stop

# compile_commands.json for CLion, clangd and clang-tidy: the compiler commands of a real build,
# written out by clang itself, minus the flags only Apple's clang knows and the module flags
# (Homebrew's clang-tidy cannot use them). Machine-specific, so git-ignored. In CLion open this
# file as the project.
compdb: project
	rm -rf build/cdb
	$(XCODEBUILD) CODE_SIGNING_ALLOWED=NO RUN_CLANG_STATIC_ANALYZER=NO \
		OTHER_CFLAGS='$$(inherited) -gen-cdb-fragment-path $(CURDIR)/build/cdb' clean build
	clang++ -std=c++20 -fsyntax-only -gen-cdb-fragment-path build/cdb Tests/report_test.cpp
	(echo '['; cat build/cdb/*.json | sed -E \
		-e 's/"-ivfsstatcache", "[^"]*", //' \
		-e 's/"-Xclang", "-(clang-vendor-feature=|fno-odr-hash-protocols|Wno-error=allocator-wrappers)[^"]*", //g' \
		-e 's/"-(fmodules|gmodules|fbuild-session-file=)[^"]*", //g' \
		-e '$$ s/,$$//'; echo ']') > compile_commands.json

# clang-format and swift-format ship with Xcode; clang-tidy and SwiftLint come from Homebrew
# (`brew install llvm swiftlint`). The compiler's own checks (warnings as errors, Swift 6
# concurrency, the Clang static analyzer) run on every build: see project.yml.
C_SOURCES = Driver/*.cpp Driver/*.h Driver/*.iig Tests/*.cpp App/*.c App/*.h
SWIFT_SOURCES = App Tools Tests
# Homebrew does not put LLVM on the PATH.
CLANG_TIDY ?= $(shell brew --prefix llvm 2>/dev/null)/bin/clang-tidy

lint: compile_commands.json
	xcrun clang-format --dry-run --Werror $(C_SOURCES)
	xcrun swift-format lint --strict --recursive $(SWIFT_SOURCES)
	$(CLANG_TIDY) --quiet -p . Driver/*.cpp Tests/*.cpp App/*.c
	swiftlint lint --strict --quiet

compile_commands.json:
	$(MAKE) compdb

format:
	xcrun clang-format -i $(C_SOURCES)
	xcrun swift-format format --in-place --recursive $(SWIFT_SOURCES)

# raikiri-probe: prints the published gamepad's HID reports and GameController input.
probe:
	@mkdir -p build
	swiftc -O -swift-version 6 -warnings-as-errors -o build/raikiri-probe Tools/probe/main.swift

# Draws the app's icon from the app's picture of the controller into App/Assets.xcassets. The
# icon files are kept in the repository: run this after the picture changes.
icon:
	@mkdir -p build
	swiftc -O -swift-version 6 -warnings-as-errors -o build/raikiri-icon \
		App/ControllerPicture.swift App/ControllerOutline.swift App/LiveInput.swift App/Theme.swift \
		Tools/icon/main.swift
	build/raikiri-icon

# Report translation and settings parsing tests; they need no device and no signing. The C++
# checks are static_asserts, so a failure there is a compile error.
test:
	@mkdir -p build
	clang++ -std=c++20 -Wall -Wextra -Werror -o build/report_test Tests/report_test.cpp
	build/report_test
	swiftc -swift-version 6 -warnings-as-errors -o build/settings_test App/ControllerSettings.swift Tests/settings_test.swift
	build/settings_test

project:
	@test -n "$(BUNDLE_ID_PREFIX)" || { echo "set BUNDLE_ID_PREFIX (see the top of the Makefile)"; exit 1; }
	BUNDLE_ID_PREFIX=$(BUNDLE_ID_PREFIX) xcodegen generate --quiet

# Compile check only: macOS does not load an unsigned driver.
build: project
	$(XCODEBUILD) CODE_SIGNING_ALLOWED=NO build

# Signs with Apple Development. This CHANGES YOUR DEVELOPER ACCOUNT: Xcode registers both bundle IDs
# and this Mac, adds the DriverKit capabilities and creates development provisioning profiles.
sign: project
	@test -n "$(DEVELOPMENT_TEAM)" || { echo "set DEVELOPMENT_TEAM (see the top of the Makefile)"; exit 1; }
	$(XCODEBUILD) DEVELOPMENT_TEAM=$(DEVELOPMENT_TEAM) -allowProvisioningUpdates -allowProvisioningDeviceRegistration build

# System extensions can only be activated from an app in /Applications.
install:
	rm -rf /Applications/$(APP_NAME)
	ditto $(APP) /Applications/$(APP_NAME)
	# ditto keeps the build's dates, and macOS goes on showing the icon it cached for them.
	touch /Applications/$(APP_NAME)

clean:
	rm -rf build Raikiri.xcodeproj

# The GitHub Actions runner that CI's jobs run on (see .github/workflows/ci.yml). It runs as a
# service of this user, which exists only between these two commands: a service left
# installed would start the runner at every login. While it is stopped the jobs wait in
# GitHub's queue. `.service` is the file the runner keeps while its service is installed.
RUNNER_DIR ?= $(HOME)/actions-runner

github-runner-start:
	cd $(RUNNER_DIR) && { test -f .service || ./svc.sh install; } && ./svc.sh start

github-runner-stop:
	cd $(RUNNER_DIR) && ./svc.sh uninstall
