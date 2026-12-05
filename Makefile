# Tra — build, test and packaging helpers.
#
#   make build        build bin/tra for the host platform
#   make install      install to $(PREFIX)/bin (default /usr/local)
#   make check        gofmt + go vet + unit tests
#   make cross        build release binaries for Linux/macOS/Windows
#   make archives     package dist/*.tar.gz and dist/*.zip + checksums
#   make clean        remove build outputs and local caches

BINARY   := tra
MODULE   := github.com/Qiuxile/Tra
GO       ?= go
GOFLAGS  := -trimpath
DIST     := dist
UNIX_INSTALL := packaging/unix/install.sh
BIN      := bin
PREFIX   ?= /usr/local
BINDIR   ?= $(PREFIX)/bin
DESTDIR  ?=
SHA256SUM ?= sha256sum

# Prefer the current git tag (v2.2.5 -> 2.2.5); fall back to the source
# version when building outside a checkout.
VERSION ?= $(shell git describe --tags --always --dirty 2>/dev/null | sed 's/^v//')
ifeq ($(strip $(VERSION)),)
VERSION := 2.2.5
endif

LDFLAGS := -s -w -X $(MODULE)/internal/tra.Version=$(VERSION)
BUILD_OS := $(if $(GOOS),$(GOOS),$(shell $(GO) env GOOS))
EXE     := $(if $(filter windows,$(BUILD_OS)),.exe,)

.PHONY: all build build-windows test test-race vet fmt fmt-check check cross archives install uninstall clean

all: build

build:
	@mkdir -p "$(BIN)"
	$(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(BIN)/$(BINARY)$(EXE)" ./cmd/tra

# Windows binary consumed by packaging/windows/setup.iss.
build-windows:
	@mkdir -p "$(DIST)"
	CGO_ENABLED=0 GOOS=windows GOARCH=amd64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/Tra.exe" ./cmd/tra

test:
	$(GO) test ./...

test-race:
	$(GO) test -race ./...

vet:
	$(GO) vet ./...

fmt:
	gofmt -w .

fmt-check:
	@out="$$(gofmt -l .)"; if [ -n "$$out" ]; then echo "unformatted files:"; echo "$$out"; exit 1; fi

check: fmt-check vet test

cross:
	@mkdir -p "$(DIST)"
	CGO_ENABLED=0 GOOS=linux   GOARCH=amd64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/tra-linux-amd64" ./cmd/tra
	CGO_ENABLED=0 GOOS=linux   GOARCH=arm64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/tra-linux-arm64" ./cmd/tra
	CGO_ENABLED=0 GOOS=darwin  GOARCH=amd64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/tra-darwin-amd64" ./cmd/tra
	CGO_ENABLED=0 GOOS=darwin  GOARCH=arm64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/tra-darwin-arm64" ./cmd/tra
	CGO_ENABLED=0 GOOS=windows GOARCH=amd64 $(GO) build $(GOFLAGS) -ldflags "$(LDFLAGS)" -o "$(DIST)/tra-windows-amd64.exe" ./cmd/tra

archives: cross
	@for target in tra-linux-amd64 tra-linux-arm64 tra-darwin-amd64 tra-darwin-arm64; do \
		rm -rf "$(DIST)/stage"; mkdir -p "$(DIST)/stage"; \
		cp "$(DIST)/$$target" "$(DIST)/stage/tra"; \
		cp README.md LICENSE "$(DIST)/stage/"; \
		cp "$(UNIX_INSTALL)" "$(DIST)/stage/install.sh"; \
		chmod 0755 "$(DIST)/stage/install.sh"; \
		tar -czf "$(DIST)/$$target.tar.gz" -C "$(DIST)/stage" tra install.sh README.md LICENSE; \
	done
	@rm -rf "$(DIST)/stage"; mkdir -p "$(DIST)/stage"
	@cp "$(UNIX_INSTALL)" "$(DIST)/install.sh"
	@chmod 0755 "$(DIST)/install.sh"
	@cp "$(DIST)/tra-windows-amd64.exe" "$(DIST)/stage/tra.exe"
	@cp README.md LICENSE "$(DIST)/stage/"
	@cp packaging/windows/install.bat packaging/windows/uninstall.bat "$(DIST)/stage/"
	@(cd "$(DIST)/stage" && zip -q ../tra-windows-amd64.zip tra.exe install.bat uninstall.bat README.md LICENSE)
	@rm -rf "$(DIST)/stage"
	@cd "$(DIST)" && $(SHA256SUM) *.tar.gz *.zip install.sh > checksums.txt

install: build
	install -d "$(DESTDIR)$(BINDIR)"
	install -m 0755 "$(BIN)/$(BINARY)$(EXE)" "$(DESTDIR)$(BINDIR)/$(BINARY)$(EXE)"

uninstall:
	rm -f "$(DESTDIR)$(BINDIR)/$(BINARY)$(EXE)"

clean:
	rm -rf "$(BIN)" "$(DIST)" .build .gocache
