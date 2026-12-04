# Pterodactyl FiveM

Run FiveM for GTAV Legacy or Enhanced on a Debian 12 `linux/amd64` image. The server downloads its Cfx.re artifact on first start and checks for updates on subsequent starts by default.

## Install or update the egg

1. Download [egg-pterodactyl-fivem.json](egg-pterodactyl-fivem.json) and import it in the Pterodactyl admin panel. For an existing server, update its egg and select the current FiveM image in the server's Startup settings.
2. Select the Legacy or Enhanced image. To override the selected image’s edition, set **FiveM Edition**. Set your Cfx.re server key and choose whether to use txAdmin.
3. Allocate a FiveM port and, if you use txAdmin, a separate allocation matching **txAdmin Port**.
4. Start the server. For txAdmin, follow the setup instructions in the console. For direct startup, edit `server.cfg` and add the resources you want to run.

| Service | Default port | Protocol |
| --- | --- | --- |
| FiveM | 30120 | TCP and UDP |
| txAdmin | 40120 | TCP |

## Artifact updates

| Startup variable | Default | Behavior |
| --- | --- | --- |
| `FIVEM_EDITION` | Image default | Selects `legacy` or `enhanced`. Enable auto-update before restarting to switch editions. |
| `AUTO_UPDATE` | `1` | Checks for an update on each start. Use `0` to keep the installed artifact. A fresh server downloads its selected artifact even with updates disabled. |
| `FIVEM_VERSION` | `latest` | Legacy only. Use `latest`, `recommended`, or a full artifact build ID from the [Legacy Linux listing](https://runtime.fivem.net/artifacts/fivem/build_proot_linux/master/). |

Enhanced follows the current Linux artifact listed on the [official Cfx.re server download page](https://docs.fivem.net/docs/server-download/). If the selected artifact is already installed, startup skips the download. If an update fails, startup uses the installed artifact for the selected edition when available.

The updater replaces the `alpine/` runtime directory. Your `server.cfg`, custom resources, and `txData/` stay in the server directory. Enhanced may require converting Legacy 3D assets. See the [Cfx.re Enhanced announcement](https://forum.cfx.re/t/5412858) for compatibility details.

## Container images

[The build workflow](.github/workflows/fivem.yml) publishes both images from the same Dockerfile on relevant pushes to `main`, weekly, or on manual dispatch.

| Image | Edition when `FIVEM_EDITION` is unset |
| --- | --- |
| `ghcr.io/luxxy-gf/pterodactyl-fivem:latest` | Legacy |
| `ghcr.io/luxxy-gf/pterodactyl-fivem:enhanced` | Enhanced |

GitHub Actions needs write access to the GHCR package. It uses `REGISTRY_TOKEN` when configured and otherwise uses the repository's `GITHUB_TOKEN`.

## Support

Open an [issue](https://github.com/Luxxy-GF/pterodactyl-fivem/issues) for problems with the egg or image.

## Credits

Luxxy-GF maintains this egg. It is based on parkervcp’s original FiveM egg.

## License

See [LICENSE](LICENSE) for the GNU General Public License v3.
