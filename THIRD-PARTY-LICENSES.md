# Third-party licenses

Capnia itself is licensed under the [Apache License 2.0](LICENSE).
Its store package (`.iq`) only contains its own code and resources: no third-party library is compiled in.
The watch fonts it uses are the system fonts of each watch and are not shipped with the app.

> Keep this list up to date when a tool or library is added, removed or upgraded.

## Build tools (not in the `.iq` package)

| Component | Version | License | Copyright / source |
|---|---|---|---|
| Garmin Connect IQ SDK (`monkeyc` compiler, Toybox API, simulator, device files) | 9.3.0 | Connect IQ SDK License Agreement (proprietary; not redistributed in this repository) | Garmin Ltd. — https://developer.garmin.com/connect-iq/sdk/ |
| connect-iq-sdk-manager-cli (CI only: downloads the SDK) | 0.8.4 | Apache-2.0 | Johan Lindell — https://github.com/lindell/connect-iq-sdk-manager-cli |
| Ruff (CI only: Python lint) | 0.14 | MIT | Astral — https://github.com/astral-sh/ruff |

## Asset tools (`tools/`, not in the `.iq` package)

The Python scripts in `tools/` generate the icons, screenshots and Store images.

| Component | Version | License | Copyright / source |
|---|---|---|---|
| Python | 3.x | PSF-2.0 | Python Software Foundation — https://www.python.org/ |
| Pillow | — | MIT-CMU | Jeffrey A. Clark and contributors — https://github.com/python-pillow/Pillow |
| NumPy | — | BSD-3-Clause | NumPy developers — https://numpy.org/ |

The text of the Store images is drawn with Segoe UI and Arial (Microsoft Windows fonts), installed on the computer that runs the
scripts. The font files themselves are not part of this repository.

## Images

The logo (`logo.jpg`), the launcher icons (`icons/`, made from the logo by `tools/gen_assets.py`) and the Store images were made for this project and include no third-party artwork.
They are not covered by the Apache License: see *Names and logos* in [`NOTICE.md`](NOTICE.md).
