NVIM ?= nvim

.PHONY: test format format-check

test:
	$(NVIM) --headless --clean -u tests/minimal_init.lua -i NONE -n -l tests/run.lua

format:
	stylua lua plugin tests

format-check:
	stylua --check lua plugin tests
