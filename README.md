# Dev Upgrade

A Bash script that updates development tools and reports the result of each update.

## What it updates

| Tool | Update behavior |
| --- | --- |
| mise-managed tools | Runs `mise upgrade --yes`. This updates tools managed by mise, including Bun and uv when configured. It does not update mise itself. |
| Composer | No separate Composer updater is run; Composer comes from the mise-managed PHP installation. |
| CLIamp | If the `cliamp` command is installed, reruns the official installer. |
| Laravel CLI | If the `laravel` command is installed, reruns the official installer. |
| GitHub Copilot CLI | If the `copilot` command is installed, runs `copilot update`. |

For non-interactive runs, the script appends `~/.local/bin`, `~/.laravel/bin`, and the mise shims directory to `PATH`, so installed commands in those locations can be found.

Tools that are not installed are not installed by this script: the CLIamp, Laravel CLI, and Copilot CLI update steps only run when their commands are found. The script does not update Arch Linux packages or other system packages.

## Requirements

Run the script with Bash. `mise` is required to update mise-managed tools. `curl` is required only when CLIamp or Laravel CLI is installed and therefore eligible for updating. Network access is required for updates that contact remote services.

If `mise` is missing, or `curl` is missing when an installed CLIamp or Laravel CLI needs updating, the script reports a failure. Missing optional CLIamp, Laravel CLI, or Copilot CLI commands are simply not updated. The script exits with a non-zero status if an update fails or a required command is missing.

## Usage

```bash
chmod +x dev_upgrade.sh
./dev_upgrade.sh
```

The script continues through the available updates, printing `⏳` while each update runs, `✅` after success, and `❌` for failures. At the end it reports the success and failure counts.

## License

Distributed under the [MIT License](LICENSE).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md) for contribution guidelines.
