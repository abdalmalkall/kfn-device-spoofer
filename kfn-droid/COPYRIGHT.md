# Copyright and licensing

KFN Droid alpha is based on [Husk 3.4](https://github.com/Leviidev/Husk/releases/tag/3.4), authored by Leviidev and other upstream contributors. Husk is GPL-2.0-or-later; QEMU and components retain their own corresponding license terms.

We do not claim ownership of Husk's Android runtime. The KFN changes in this repository rebrand and package the signed Husk 3.4 IPA into rootless Debian application packages. Corresponding upstream source: https://github.com/Leviidev/Husk/tree/3.4 . The KFN modifications are available in the same public repository as this file.

For the original license text, consult the upstream LICENSE file. A copy is included in `/var/jb/usr/share/doc/kfn-droid/LICENSE` in the installed primary package. Users can use, modify, and redistribute the covered software under the GPL and respective component licenses.

Alpha6 builds the app executable from the pinned [Husk source commit](https://github.com/Leviidev/Husk/tree/acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a) and [KFN's patch](husk-3.4-alpha6.patch). The Actions artifact includes the patched tree, license and build scripts in `KFN-Droid-alpha6-source.tar.gz`. The bundled QEMU library comes from the checksum-verified Husk 3.4 release. Its pinned QEMU fork and other dependency source locations are recorded in Husk's [sources.sh](https://github.com/Leviidev/Husk/blob/acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a/scripts/sources.sh), with the iOS changes in `patches/`, `src/ios-jit/` and `scripts/integrate_husk.sh` in the same tree. Existing component notices remain in the bundle.

Alpha7 applies an additional [GPL-licensed patch](husk-3.4-alpha7.patch).
The Actions source archive includes the pinned Husk tree, both patches, the
transfer regression tests, and the build and packaging scripts.

Alpha8 applies [fix_alpha8.py](fix_alpha8.py) and the Arabic localization resources. The matching source archive is supplied alongside the Debian packages at https://abdalmalkall.github.io/kfn-device-spoofer/sources/KFN-Droid-alpha8-source.tar.gz . The version remains experimental; sound-device snapshots are unsupported and device acceptance is pending.

Alpha9 includes the low-memory boot mitigations and the alpha8 Arabic resources in the signed app. Matching source: https://abdalmalkall.github.io/kfn-device-spoofer/sources/KFN-Droid-alpha9-source.tar.gz .
