APP := .build/OpenNag.app
SWIFT := xcrun swiftc -swift-version 6 -target $(shell uname -m)-apple-macosx26.0
SOURCES := $(wildcard Sources/*.swift)

.PHONY: build run check
build: $(APP)/Contents/MacOS/OpenNag

$(APP)/Contents/MacOS/OpenNag: $(SOURCES) Info.plist Makefile
	mkdir -p $(APP)/Contents/MacOS
	cp Info.plist $(APP)/Contents/
	$(SWIFT) -O $(SOURCES) -o $@
	codesign --force --sign - $(APP)

run: build
	open $(APP)

check: build .build/Acceptance
	plutil -lint $(APP)/Contents/Info.plist
	codesign --verify --strict $(APP)
	.build/Acceptance

.build/Acceptance: $(filter-out Sources/OpenNagApp.swift,$(SOURCES)) $(wildcard Checks/*.swift) Makefile
	mkdir -p .build
	$(SWIFT) $(filter %.swift,$^) -o $@
