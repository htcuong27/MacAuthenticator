.PHONY: build test run app dmg install clean

build:
	swift build

test:
	swift test

run:
	swift run MacAuthenticator

app:
	./scripts/build-app.sh

dmg:
	./scripts/build-app.sh --dmg

install:
	./scripts/build-app.sh --install

clean:
	swift package clean
	rm -rf dist
