# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

A terminal UI application launcher written in Zig. The project is in its initial setup phase.

## Build & Run

```bash
# Build the project
zig build

# Run directly
zig build run

# Run tests
zig build test

# Run a single test file
zig test src/some_file.zig

# Check for compile errors without producing output
zig build-exe src/main.zig --dry-run
```

## Zig Version

Check the required Zig version in `build.zig.zon` under the `minimum_zig_version` field.

## Architecture

To be documented as the project grows. Expected structure:
- `src/main.zig` — entry point, initializes terminal and event loop
- `src/ui/` — TUI rendering components
- `src/launcher/` — application discovery and launching logic
- `build.zig` — build system configuration
- `build.zig.zon` — package manifest and dependencies

## Dependencies

Dependencies are declared in `build.zig.zon` and fetched via `zig fetch`. After adding a dependency, run `zig build` to fetch and cache it.
