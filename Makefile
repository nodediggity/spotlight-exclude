PREFIX ?= $(HOME)/.local
BINDIR := $(PREFIX)/bin
NAME := spotlight-exclude
BIN := .build/$(NAME)

.DEFAULT_GOAL := help
.PHONY: help build install uninstall test clean

help: ## Show this help
	@echo "usage: make <target> [PREFIX=dir]"
	@echo
	@awk 'BEGIN {FS = ":.*## "} /^[a-z]+:.*## / {printf "  %-10s %s\n", $$1, $$2}' $(MAKEFILE_LIST)
	@echo
	@echo "PREFIX defaults to ~/.local, so install goes to ~/.local/bin."

build: $(BIN) ## Compile to .build/spotlight-exclude

$(BIN): $(NAME).swift
	@mkdir -p .build
	swiftc -O $(NAME).swift -o $(BIN)

install: $(BIN) ## Build and install to PREFIX/bin
	install -d "$(BINDIR)"
	install -m 755 $(BIN) "$(BINDIR)/$(NAME)"
	@case ":$$PATH:" in \
	    *":$(BINDIR):"*) ;; \
	    *) echo; \
	       echo "$(BINDIR) is not on your PATH. Add it with:"; \
	       echo; \
	       echo "    echo 'export PATH=\"$(BINDIR):\$$PATH\"' >> ~/.zshrc && source ~/.zshrc"; \
	       echo ;; \
	esac

uninstall: ## Remove PREFIX/bin/spotlight-exclude
	rm -f "$(BINDIR)/$(NAME)"

test: $(BIN) ## Build and run the smoke tests
	BIN=$(BIN) tests/smoke.sh

clean: ## Delete build output
	rm -rf .build
