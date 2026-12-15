# Nima TV Classic 1.1 — Fire OS 5 / API 22
Native Java; static themes (mountains, sea, beach hut, lake, dark) with three optional CC0/public-domain photo assets bundled at build time; if downloads fail, vector fallbacks remain. Own image import if a document picker is installed. Clock, date, favorites, hide/unhide, installed apps list, app info, uninstall confirmation for user apps, limited optional package disable/enable command display, reversible animation settings, separate 60–100% overscan profiles.
Photo credits: Wikimedia Commons files Beach sunset (Unsplash).jpg, Beach hut on stilts (Unsplash).jpg, Sunset over lake.jpg. No downloads at runtime.
Install APK using ADB or sideloading. In connected Fire TV shell:
```
pm grant nima.tv.classic android.permission.WRITE_SECURE_SETTINGS
am start -n nima.tv.classic/.Home
```
If permission is denied, frame and performance changes may not work. Some apps ignore overscan. Profiles apply at launch and home return; optional accessibility bridge supports other launch paths where available.
Default Home: see HOME-SETUP.md. Requires a separate authorized privileged setup on Tank 688806320 for direct replacement, or optional accessibility redirect. APK cannot elevate itself. Do not disable Amazon launcher package or Prime player com.amazon.avod. Preinstalled apps can be hidden; optional package actions require authorized privileged shell on this firmware. No bulk removals.
Restore prior overscan: wm overscan 154,41,154,131; factory: wm overscan reset.
Build: JDK 17, Android platform/build-tools 35, Python Pillow; bash nima-classic/build.sh. Debug signing key generated in out/; preserve it locally for updates. Clean CI builds use a different key unless a persistent signing configuration is supplied.
Not hardware-tested. Verify build and device behavior before making permanent system changes.
