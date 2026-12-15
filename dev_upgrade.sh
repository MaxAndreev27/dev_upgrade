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

install_or_update_ollama() {
	local installed_version=''
	local latest_release_url
	local latest_version
	local version_output

	version_output="$(ollama --version 2>/dev/null)"
	if [[ "$version_output" =~ ([0-9]+(\.[0-9]+)+) ]]; then
		installed_version="${BASH_REMATCH[1]}"
	fi
	latest_release_url="$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/ollama/ollama/releases/latest)"
	latest_version="${latest_release_url##*/v}"

	if [[ ! "$latest_version" =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
		printf '❌ Could not determine the latest Ollama version\n' >&2
		return 1
	fi

	if [[ -n "$installed_version" ]] && [[ "$(printf '%s\n%s\n' "$installed_version" "$latest_version" | sort -V | tail -n 1)" == "$installed_version" ]]; then
		printf 'Ollama %s is already up to date\n' "$installed_version"
		return 0
	fi

	printf 'Updating Ollama from %s to %s\n' "${installed_version:-not installed}" "$latest_version"
	curl -fsSL https://ollama.com/install.sh | sh
}

update_lazydocker() (
	local target="$HOME/.local/bin/lazydocker"
	local installed_output installed_version latest_url latest_version newest
	local archive release_url temp_dir checksum='' hash filename candidate_output

	if [[ "$(command -v lazydocker)" != "$target" || ! -f "$target" || -L "$target" ]]; then
		printf '❌ LazyDocker is not a regular binary at %s\n' "$target" >&2
		return 1
	fi
	if [[ "$(uname -s)" != Linux || "$(uname -m)" != x86_64 ]]; then
		printf '❌ LazyDocker update supports Linux x86_64 only\n' >&2
		return 1
	fi
	if ! installed_output="$("$target" --version)" ||
		[[ ! "$installed_output" =~ (^|[[:space:]])Version:[[:space:]]*([0-9]+(\.[0-9]+)+)($|[[:space:]]) ]]; then
		printf '❌ Could not determine installed LazyDocker version\n' >&2
		return 1
	fi
	installed_version="${BASH_REMATCH[2]}"
	if ! latest_url="$(curl -fsSL -o /dev/null -w '%{url_effective}' https://github.com/jesseduffield/lazydocker/releases/latest)" ||
		[[ ! "$latest_url" =~ ^https://github\.com/jesseduffield/lazydocker/releases/tag/v([0-9]+(\.[0-9]+)+)$ ]]; then
		printf '❌ Could not determine latest LazyDocker version\n' >&2
		return 1
	fi
	latest_version="${BASH_REMATCH[1]}"
	if ! newest="$(printf '%s\n%s\n' "$installed_version" "$latest_version" | sort -V | tail -n 1)"; then
		printf '❌ Could not compare LazyDocker versions\n' >&2
		return 1
	fi
	if [[ "$newest" == "$installed_version" ]]; then
		printf 'LazyDocker %s is already up to date\n' "$installed_version"
		return 0
	fi

	archive="lazydocker_${latest_version}_Linux_x86_64.tar.gz"
	release_url="https://github.com/jesseduffield/lazydocker/releases/download/v${latest_version}"
	if ! temp_dir="$(mktemp -d "$HOME/.local/bin/.lazydocker-update.XXXXXXXX")"; then
		printf '❌ Could not create LazyDocker temporary directory\n' >&2
		return 1
	fi
	trap 'rm -f -- "$temp_dir/$archive" "$temp_dir/checksums.txt" "$temp_dir/lazydocker" "$temp_dir/lazydocker.new"; rmdir -- "$temp_dir"' EXIT
	trap 'exit 1' HUP INT TERM

	printf 'Updating LazyDocker from %s to %s\n' "$installed_version" "$latest_version"
	if ! curl -fsSL -o "$temp_dir/$archive" "$release_url/$archive" ||
		! curl -fsSL -o "$temp_dir/checksums.txt" "$release_url/checksums.txt"; then
		printf '❌ Could not download LazyDocker release\n' >&2
		return 1
	fi
	while read -r hash filename; do
		if [[ "$filename" == "$archive" || "$filename" == "*$archive" ]]; then
			if [[ -n "$checksum" || ! "$hash" =~ ^[[:xdigit:]]{64}$ ]]; then
				printf '❌ Invalid LazyDocker checksum entry\n' >&2
				return 1
			fi
			checksum="$hash"
		fi
	done < "$temp_dir/checksums.txt"
	if [[ -z "$checksum" ]] ||
		! (cd "$temp_dir" && printf '%s  %s\n' "$checksum" "$archive" | sha256sum --check --status); then
		printf '❌ LazyDocker checksum verification failed\n' >&2
		return 1
	fi
	if ! tar -xzf "$temp_dir/$archive" -C "$temp_dir" lazydocker ||
		[[ ! -f "$temp_dir/lazydocker" || -L "$temp_dir/lazydocker" ]] ||
		! chmod 0755 "$temp_dir/lazydocker" ||
		! candidate_output="$("$temp_dir/lazydocker" --version)" ||
		[[ ! "$candidate_output" =~ (^|[[:space:]])Version:[[:space:]]*([0-9]+(\.[0-9]+)+)($|[[:space:]]) ]] ||
		[[ "${BASH_REMATCH[2]}" != "$latest_version" ]]; then
		printf '❌ Invalid LazyDocker binary in release archive\n' >&2
		return 1
	fi
	if ! install -m 0755 "$temp_dir/lazydocker" "$temp_dir/lazydocker.new" ||
		! mv -fT -- "$temp_dir/lazydocker.new" "$target"; then
		printf '❌ Could not install LazyDocker\n' >&2
		return 1
	fi
)

printf 'Starting development tools update...\n'

# mise: сам себя, затем все инструменты из ~/.config/mise/config.toml
# (node, bun, pnpm, а также uv/python, если они когда-нибудь переедут под mise).
if require_command mise; then
	run_update 'mise' mise self-update
	run_update 'mise tools (node, bun, pnpm)' mise upgrade --yes
fi

# bun вне mise (например, на новой машине) — обновляем его собственным способом.
if require_command bun && [[ "$(command -v bun)" != "$HOME/.local/share/mise/"* ]]; then
	run_update 'Bun (standalone)' bun upgrade
fi

if require_command curl; then
	run_update 'DDEV' bash -o pipefail -c 'curl -fsSL https://ddev.com/install.sh | bash'
	run_update 'CLIamp' bash -o pipefail -c 'curl -fsSL https://cliamp.stream/install.sh | sh'
	if [[ -x "$HOME/.laravel/bin/laravel" ]]; then
		run_update 'Laravel CLI' bash -o pipefail -c 'curl -fsSL https://laravel.com/install.sh | sh'
	fi
fi

if require_command flyctl; then
	run_update 'Flyctl' flyctl version update
fi

if require_command opencode; then
	run_update 'OpenCode' opencode upgrade
fi

if require_command curl; then
	run_update 'Ollama' install_or_update_ollama
fi

if require_command lazydocker && require_command curl; then
	run_update 'LazyDocker' update_lazydocker
fi

if require_command copilot; then
	run_update 'GitHub Copilot CLI' copilot update
fi

if require_command composer; then
	run_update 'Composer' sudo composer self-update
fi

# uv пока standalone. Если позже переедет под mise — обновим через mise.
if require_command uv; then
	if [[ "$(command -v uv)" == "$HOME/.local/share/mise/"* ]]; then
		run_update 'uv' mise upgrade uv
	else
		run_update 'uv' uv self update
	fi
fi

printf '\nUpdate complete: ✅ %d succeeded, ❌ %d failed or skipped\n' \
	"$successful_updates" "$failed_updates"

((failed_updates == 0))
