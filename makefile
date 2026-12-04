# nsh-swiftui — build, test, and the release pipeline.
# Run `make help` for the list of targets.

.DEFAULT_GOAL := help
SHELL         := /bin/bash

DIST_DIR      ?= dist

.PHONY: help build test lint format clean

help: ## Show this help message.
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort \
	  | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-18s\033[0m %s\n", $$1, $$2}'

# ── Build & test ──────────────────────────────────────────────────────────────

build: ## Build the package (debug).
	@swift build

test: ## Run the test suite and keep the results bundle for CI.
	@mkdir -p .build/test-results
	@swift test --parallel --xunit-output .build/test-results/results.xml

lint: ## Lint with swift-format (.swift-format at the root).
	@swift format lint --strict --recursive Sources Tests Package.swift

format: ## Rewrite sources with swift-format.
	@swift format --in-place --recursive Sources Tests Package.swift

clean: ## Remove build products.
	@rm -rf .build $(DIST_DIR)

# ── Examples ──────────────────────────────────────────────────────────────────
# MarkdownEditor as a Tuist-generated Xcode project. Its GalleryModule
# is a gitignored build output staged by the example's prepare.py.

EDITOR_DIR     := Examples/MarkdownEditor
EDITOR_DERIVED := $(EDITOR_DIR)/.build/xcode
EDITOR_APP     := $(EDITOR_DERIVED)/Build/Products/Debug/MarkdownEditor.app

.PHONY: generate markdown-editor-project markdown-editor-build markdown-editor-run markdown-editor-clean

generate: markdown-editor-build ## Generate and build MarkdownEditor, then open the project in Xcode.
	@open -a Xcode "$(EDITOR_DIR)/MarkdownEditor.xcodeproj"

markdown-editor-project: ## Generate the MarkdownEditor Xcode workspace with Tuist.
	@python3 "$(EDITOR_DIR)/prepare.py"
	@cd $(EDITOR_DIR) && tuist generate --no-open

markdown-editor-build: markdown-editor-project ## Build the MarkdownEditor app (Debug) with xcodebuild.
	@xcodebuild build -workspace $(EDITOR_DIR)/MarkdownEditor.xcworkspace \
	  -scheme MarkdownEditor -configuration Debug -destination 'platform=macOS,arch=$(shell uname -m)' \
	  -derivedDataPath $(EDITOR_DERIVED) -quiet

markdown-editor-run: markdown-editor-build ## Build and launch the MarkdownEditor app.
	@open $(EDITOR_APP)

markdown-editor-clean: ## Remove the generated MarkdownEditor project and its build products.
	@rm -rf $(EDITOR_DIR)/MarkdownEditor.xcodeproj $(EDITOR_DIR)/MarkdownEditor.xcworkspace \
	  $(EDITOR_DIR)/Derived $(EDITOR_DERIVED)

.PHONY: gallery-project gallery-build gallery-run gallery-clean
gallery-project: markdown-editor-project
gallery-build: markdown-editor-build
gallery-run: markdown-editor-run
gallery-clean: markdown-editor-clean

# Release lanes follow exegia/corpora-template. VERSION tracks the SwiftPM tag.
FLOW := .github/scripts
BUMP ?= auto
TO ?= origin/dev

.PHONY: ci pack pkg-version version-set version-check next-version pr-guard \
        promote-pr cut-release release-branch release-pr tag-release release-notes \
        delete-branch sync-lanes bootstrap-lanes rulesets-diff rulesets-apply \
        repo-bootstrap spi-check spi-url

ci: version-check test ## Test the macOS package and compile an optimized build.
	@swift build -c release

pack: version-check ## Archive committed sources and write a SHA-256 checksum.
	@set -eu; v="$$(git show HEAD:VERSION)"; mkdir -p "$(DIST_DIR)"; \
	 git archive --format=zip --prefix=nsh-swiftui/ -o "$(DIST_DIR)/nsh-swiftui-$$v.zip" HEAD; \
	 (cd "$(DIST_DIR)" && shasum -a 256 "nsh-swiftui-$$v.zip" > "nsh-swiftui-$$v.zip.sha256")

pkg-version: version-check ## Print the Swift package release version.
	@cat VERSION

version-set:
	@$(FLOW)/version.sh set "$$VERSION"

version-check:
	@$(FLOW)/version.sh check

next-version:
	@$(FLOW)/semver.sh next "$(BUMP)" "$(TO)"

pr-guard:
	@$(FLOW)/pr-guard.sh

release-branch: cut-release

bootstrap-lanes promote-pr cut-release release-pr tag-release release-notes delete-branch sync-lanes:
	@$(FLOW)/release.sh $@

rulesets-diff rulesets-apply:
	@$(FLOW)/apply-rulesets.sh $(patsubst rulesets-%,%,$@)

repo-bootstrap: ## Create the release lanes and apply their GitHub settings.
	@$(FLOW)/bootstrap.sh

spi-url:
	@gh repo view --json url --jq '.url + ".git"'

spi-check: ## Check the public origin and stable remote tag for initial SPI submission.
	@swift package dump-package >/dev/null
	@test "$$(gh repo view --json visibility --jq .visibility)" = PUBLIC
	@git ls-remote --tags --refs origin | grep -Eq 'refs/tags/v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$$' || \
	 { echo "SPI submission requires a stable version tag on origin."; exit 1; }
	@$(MAKE) -s spi-url
