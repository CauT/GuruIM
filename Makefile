.PHONY: verify framework schema cleanFramework cleanSchema

verify:
	bash scripts/verify_build_inputs.sh

framework schema: verify

cleanFramework cleanSchema:
	@echo "Build inputs are tracked by Git; nothing to clean."
