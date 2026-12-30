# Agent Guidelines for NixOS Dotfiles

## Development Environment
- **Enter shell**: `nix develop --no-pure-eval` or automatic via direnv
- **Run linters and formatters**: `nix build .#checks.x86_64-linux.pre-commit` (also runs automatically on git commit via git-hooks.nix)

## Build/Test Commands
- **Build system**: `nix build .#nixosConfigurations.<hostname>` (e.g., `nix build .#nixosConfigurations.carbon`)
- **Build home config**: `nix build .#homeConfigurations."alejandro@<hostname>"`
- **Test configuration**: `nix flake check` (validates all configurations)
- **Format code**: `nixfmt .` (Nix formatter, available in devshell)
- **Deploy**: `nix run github:serokell/deploy-rs -- .#<hostname>` (e.g., `.#gospel`)

## Code Style Guidelines
- **Formatter**: Use nixfmt for Nix code formatting (managed by git-hooks.nix)
- **Pre-commit**: Hooks run automatically on commit via git-hooks.nix (trailing whitespace, YAML validation, etc.)
- **Imports**: Group function parameters in curly braces, use `...` for extensibility
- **Naming**: Use camelCase for variables, kebab-case for hostnames/services
- **Module structure**: Follow `{ config, lib, pkgs, namespace, ... }:` pattern
- **Options**: Use `lib.mkEnableOption` and `lib.mkOption` with proper types and descriptions
- **Conditionals**: Use `lib.mkIf` for conditional configuration, `lib.mkMerge` for combining configs
- **Namespace**: Use `aa` namespace for custom modules (defined in flake.nix)
- **Comments**: Add descriptive comments for complex logic, especially in system configurations
- **Error handling**: Leverage Nix's built-in evaluation errors, use `lib.assertMsg` for custom assertions

## Repository Structure
- `flake.nix`: Main entry point using Snowfall lib with git-hooks.nix integration
- `systems/`: NixOS system configurations
- `homes/`: Home Manager configurations
- `modules/`: Reusable modules (nixos/ and home/)
- `packages/`: Custom package definitions
