#!/usr/bin/env bash

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
workdir="$(mktemp -d)"
cleanup() {
	rm -f -- "$workdir/home/.local/bin/lazydocker" "$workdir/home/.local/bin/other" \
		"$workdir/fixture/lazydocker" "$workdir/fixture/lazydocker_2.0.0_Linux_x86_64.tar.gz" \
		"$workdir/fixture/checksums.txt" "$workdir/downloads"
	rmdir -- "$workdir/home/.local/bin" "$workdir/home/.local" "$workdir/home" "$workdir/fixture" "$workdir"
}
trap cleanup EXIT

mkdir -p "$workdir/home/.local/bin" "$workdir/fixture"
export HOME="$workdir/home"
export PATH="$HOME/.local/bin:$PATH"
fixture="$workdir/fixture"
target="$HOME/.local/bin/lazydocker"
archive="lazydocker_2.0.0_Linux_x86_64.tar.gz"
release='2.0.0'
fail_download=''

make_binary() {
	printf '#!/usr/bin/env bash\nprintf "Version: %s\\n"\n' "$2" > "$1"
	chmod 0755 "$1"
}

make_release() {
	make_binary "$fixture/lazydocker" "$1"
	tar -czf "$fixture/$archive" -C "$fixture" lazydocker
	(cd "$fixture" && sha256sum "$archive" > checksums.txt)
}

curl() {
	local output='' url='' previous=''
	for arg in "$@"; do
		if [[ "$previous" == '-o' ]]; then output="$arg"; fi
		previous="$arg"
		url="$arg"
	done
	if [[ "$url" == */releases/latest ]]; then
		printf 'https://github.com/jesseduffield/lazydocker/releases/tag/v%s' "$release"
	elif [[ "$url" == */"$archive" ]]; then
		printf 'archive\n' >> "$workdir/downloads"
		[[ "$fail_download" != archive ]] && cp "$fixture/$archive" "$output"
	elif [[ "$url" == */checksums.txt ]]; then
		cp "$fixture/checksums.txt" "$output"
	else
		return 1
	fi
}

uname() {
	case "$1" in
		-s) printf 'Linux\n' ;;
		-m) printf 'x86_64\n' ;;
	esac
}

source <(sed -n '/^update_lazydocker() ($/,/^)/p' "$root/dev_upgrade.sh")

make_binary "$target" 1.0.0
make_release 2.0.0
update_lazydocker
[[ "$("$target" --version)" == 'Version: 2.0.0' ]]

: > "$workdir/downloads"
update_lazydocker
[[ ! -s "$workdir/downloads" ]]
make_binary "$target" 3.0.0
update_lazydocker
[[ "$("$target" --version)" == 'Version: 3.0.0' && ! -s "$workdir/downloads" ]]

make_binary "$target" 1.0.0
printf '%064d  unrelated.tar.gz\n' 0 > "$fixture/checksums.txt"
if update_lazydocker; then echo 'Missing checksum accepted' >&2; exit 1; fi
[[ "$("$target" --version)" == 'Version: 1.0.0' ]]

printf '%064d  %s\n' 0 "$archive" > "$fixture/checksums.txt"
if update_lazydocker; then echo 'Incorrect checksum accepted' >&2; exit 1; fi
[[ "$("$target" --version)" == 'Version: 1.0.0' ]]

make_release 1.5.0
if update_lazydocker; then echo 'Incorrect binary version accepted' >&2; exit 1; fi
[[ "$("$target" --version)" == 'Version: 1.0.0' ]]

fail_download=archive
if update_lazydocker; then echo 'Download failure accepted' >&2; exit 1; fi
[[ "$("$target" --version)" == 'Version: 1.0.0' ]]

mv "$target" "$HOME/.local/bin/other"
ln -s other "$target"
if update_lazydocker; then echo 'Symlink installation accepted' >&2; exit 1; fi
[[ -L "$target" && "$("$target" --version)" == 'Version: 1.0.0' ]]

printf 'LazyDocker update tests passed\n'
