# old/

Scripts from before Aksara OS 0.99. **None of them is run by the build any more.**
They are kept to read how something was made; the files they wrote are in `config/`.

| Script | What it was |
|---|---|
| `setup-v06.sh` | the 0.6/0.7 generator: wrote most of `config/` from heredocs. Not run since 0.8. |
| `polish-v06.sh`, `fix-v06.sh`, `setup-theme-stage3.sh`, `add-calamares.sh` | later layers on top of it (polish, fixes, theme, installer) |
| `build-iso-0.98.sh` | the 0.98 build: patches 7a to 7q applied to `config/`, then the build |
| `build-niri.sh` | built niri from source; now a step of `build.sh` |
| `release-0.98.sh` | published 0.98 on GitHub |
| `import-wallpapers.sh` | resized photos into the wallpaper folder |

To change the OS, edit the file in `config/` (see `docs/MAP.md`) and run `bash build.sh`.
