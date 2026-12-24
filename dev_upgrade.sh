#!/usr/bin/env bash

set -uo pipefail

successful_updates=0
failed_updates=0

# Пользовательские бинарники, Laravel CLI и mise-шимы нужны и в неинтерактивных
# запусках (cron, systemd, CI), где ~/.zshrc и ~/.zprofile не читаются.
export PATH="$PATH:$HOME/.local/bin:$HOME/.laravel/bin:$HOME/.local/share/mise/shims"

run_update() {
	local name="$1"
	shift

	printf '\n⏳ Updating %s...\n' "$name"
	if "$@"; then
		printf '✅ %s updated successfully\n' "$name"
		((successful_updates++))
	else
		printf '❌ Failed to update %s\n' "$name" >&2
		((failed_updates++))
	fi
}

require_command() {
	local command_name="$1"

	if ! command -v "$command_name" >/dev/null 2>&1; then
		printf '❌ Skipping %s: command not found\n' "$command_name" >&2
		((failed_updates++))
		return 1
	fi
}

printf 'Starting development tools update...\n'

# mise установлен пакетным менеджером; здесь обновляются только инструменты из
# ~/.config/mise/config.toml, а не сам mise. Bun и uv входят в этот список;
# отдельные update-команды для них не запускаются.
if require_command mise; then
	run_update 'mise tools' mise upgrade --yes
fi

# Composer находится внутри установки PHP, управляемой mise, отдельно не запускаем.
if command -v cliamp >/dev/null 2>&1 || command -v laravel >/dev/null 2>&1; then
	if require_command curl; then
		if command -v cliamp >/dev/null 2>&1; then
			run_update 'CLIamp' bash -o pipefail -c 'curl -fsSL https://cliamp.stream/install.sh | sh'
		fi
		if command -v laravel >/dev/null 2>&1; then
			run_update 'Laravel CLI' bash -o pipefail -c 'curl -fsSL https://laravel.com/install.sh | sh'
		fi
	fi
fi

if command -v copilot >/dev/null 2>&1; then
	run_update 'GitHub Copilot CLI' copilot update
fi

printf '\nUpdate complete: ✅ %d succeeded, ❌ %d failed or skipped\n' \
	"$successful_updates" "$failed_updates"

((failed_updates == 0))
