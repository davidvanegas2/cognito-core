# Convenience wrappers around the per-module Terraform workflow.
# These are optional — every module also works with plain `terraform -chdir=...`.
#
# Examples:
#   make apply MODULE=01-user-pool-basics
#   make destroy MODULE=04-identity-pools
#   make destroy-all          # tears everything down in the correct reverse order
#   make fmt                  # terraform fmt across the repo
#   make validate-all         # init + validate every module

MODULES_FWD  := 01-user-pool-basics 02-hosted-ui-oauth 03-lambda-triggers 04-identity-pools
MODULES_REV  := 04-identity-pools 03-lambda-triggers 02-hosted-ui-oauth 01-user-pool-basics
MODULE       ?=

.PHONY: preflight fmt validate-all apply destroy destroy-all

preflight:
	./scripts/preflight.sh

fmt:
	terraform fmt -recursive

validate-all:
	@for m in $(MODULES_FWD); do \
		echo "==> validate $$m"; \
		terraform -chdir=modules/$$m init -backend=false -input=false >/dev/null && \
		terraform -chdir=modules/$$m validate || exit 1; \
	done

apply:
	@test -n "$(MODULE)" || { echo "set MODULE=<name>, e.g. make apply MODULE=01-user-pool-basics"; exit 1; }
	terraform -chdir=modules/$(MODULE) init -input=false
	terraform -chdir=modules/$(MODULE) apply

destroy:
	@test -n "$(MODULE)" || { echo "set MODULE=<name>"; exit 1; }
	terraform -chdir=modules/$(MODULE) destroy

# Tears down everything in the safe reverse order (04 -> 01).
destroy-all:
	@for m in $(MODULES_REV); do \
		echo "==> destroying $$m"; \
		terraform -chdir=modules/$$m destroy -auto-approve || exit 1; \
	done
	@echo "All modules destroyed. Verify in the Cognito console (User Pools AND Identity Pools)."
