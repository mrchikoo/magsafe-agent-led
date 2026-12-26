APP = build/MagSafeLED.app

all: build/ledctl $(APP)

build/ledctl: src/ledctl.c
	@mkdir -p build
	clang -O2 -Wall -Wextra -o $@ $< -framework IOKit -framework CoreFoundation

$(APP): src/menu/main.swift src/menu/Info.plist
	@mkdir -p $(APP)/Contents/MacOS
	swiftc -O -o $(APP)/Contents/MacOS/MagSafeLED src/menu/main.swift -framework AppKit -framework IOKit
	cp src/menu/Info.plist $(APP)/Contents/Info.plist
	codesign -s - --force $(APP)

# LED daemon (needs sudo) + menu bar app in ~/Applications
install: all
	sudo sh scripts/install.sh build/ledctl
	mkdir -p ~/Applications
	rm -rf ~/Applications/MagSafeLED.app
	cp -R $(APP) ~/Applications/
	open ~/Applications/MagSafeLED.app

# add the Claude Code hooks to ~/.claude/settings.json
hooks:
	python3 scripts/claude-hooks.py install

uninstall:
	sudo sh scripts/uninstall.sh
	python3 scripts/claude-hooks.py uninstall
	-pkill -f MagSafeLED.app
	rm -rf ~/Applications/MagSafeLED.app
	rm -f ~/Library/LaunchAgents/com.claude.magsafe-led-menu.plist

clean:
	rm -rf build

.PHONY: all install hooks uninstall clean
