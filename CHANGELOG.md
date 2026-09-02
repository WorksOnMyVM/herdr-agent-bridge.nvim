# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project intends to follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Changed

- Require Herdr 0.8.2 or newer for reliable calling-pane resolution.
- Recommend `keymaps.toggle` for `<leader>aa` while preserving `open()`, `:HerdrAgentOpen`, and `keymaps.open` as
  deterministic reveal-and-focus interfaces.
- Restore a zoomed caller layout before focusing an agent from open or context-staging actions.
- Serialize view-changing actions, target splits by caller pane ID, and revalidate multi-agent selections before focus
  or terminal input.

### Fixed

- Scope agent discovery and default names to the caller's live Herdr tab, preventing actions in one tab from focusing
  or staging context into an agent pane in another tab.
- Revalidate the caller scope after asynchronous discovery and disambiguate automatic names left behind by moved
  agent panes.

### Added

- `toggle()`, `:HerdrAgentToggle`, and `keymaps.toggle` for switching between Agent View and a Herdr-native Code View.
- Herdr-managed agent pane creation, discovery, focus, and context staging.
- Safe handling for blocked agents and `agent_not_ready` startup responses.
- Built-in Neovim context and prompt provider.
- Optional Sidekick context and prompt adapter.
- User commands, opt-in keymaps, health checks, and headless tests.
