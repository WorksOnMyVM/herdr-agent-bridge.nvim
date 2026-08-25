# Contributing

Thanks for helping improve herdr-agent-bridge.nvim.

## Development setup

Requirements:

- Neovim 0.10+
- `make`
- StyLua for formatting

Run the test suite:

```bash
make test
```

Check formatting:

```bash
stylua --check lua plugin tests
```

## Design constraints

- Keep the public interface small: `setup`, `open`, `send_file`, `send_this`, `send_selection`, `prompt`, and
  `context_provider`.
- Herdr must own the agent pane directly; do not introduce nested tmux or zellij sessions.
- Context providers implement `render(template)` and `select_prompt(callback)`.
- Sidekick-specific behavior stays inside its adapter and must remain optional.
- Interactive trust and approval decisions remain human actions.
- Raw pane staging must reject terminal control bytes and must not synthesize Enter.
- Resolve the caller's live pane, tab, and workspace through `pane current --current`; inherited context can become
  stale, and agent reuse must never cross a tab boundary.
- New behavior needs a headless regression test, especially around blocked agents and terminal input.

## Pull requests

Please describe the user-visible behavior, compatibility impact, and verification performed. Keep unrelated changes in
separate pull requests.
