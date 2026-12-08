# Thin wrappers over the scripts in scripts/. The scripts stay the source of
# truth; CI calls them directly. Works with the GNU Make 3.81 macOS ships.

SUBSYSTEM := com.gurungdilip.inputmethod.Sajilo
SITE_PY   := .venv-site/bin/python
SITE_VENV := .venv-site/.installed

.DEFAULT_GOAL := help
.PHONY: help test build ci install logs bundle pkg uninstall site site-serve dict icons clean

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN {FS = ":.*## "}; {printf "  \033[1m%-11s\033[0m %s\n", $$1, $$2}'

test: ## Run the unit tests
	swift test

build: ## Compile (debug) without bundling
	swift build

ci: ## Run what CI runs: tests against Package.resolved, then bundle
	swift test --only-use-versions-from-resolved-file
	./scripts/bundle.sh

install: ## Build, install to ~/Library/Input Methods and restart the input method
	./scripts/install.sh

logs: ## Stream Sajilo's logs
	log stream --level debug --predicate 'subsystem == "$(SUBSYSTEM)"'

bundle: ## Build dist/Sajilo.app
	./scripts/bundle.sh

pkg: ## Build dist/Sajilo.pkg
	./scripts/make_pkg.sh

uninstall: ## Remove Sajilo (asks before deleting your data)
	./scripts/uninstall.sh

# A stamp file, not bin/python: that is a symlink, and touch would follow it.
$(SITE_VENV): scripts/site_requirements.txt
	python3 -m venv --clear .venv-site
	.venv-site/bin/pip install -q -r scripts/site_requirements.txt
	@touch $(SITE_VENV)

site: $(SITE_VENV) ## Build the website into _site/
	$(SITE_PY) scripts/build_site.py

site-serve: site ## Build the website and serve it at http://localhost:8000
	python3 -m http.server -d _site 8000

dict: ## Rebuild the system dictionary (~10 min, ~700 MB download)
	./scripts/corpus/run_all.sh

icons: ## Regenerate the menu-bar and palette icons
	swift scripts/make_icon.swift

clean: ## Remove .build/, dist/ and _site/ (keeps corpus caches and venvs)
	rm -rf .build dist _site
