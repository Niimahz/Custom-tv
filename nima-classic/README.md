# Nima TV Classic 1.0
Native Java launcher targeting Android 5.1 (API 22), no webview, network permission, ads or animation. Static mountain illustration and local clock. Choose favorites under Settings. Long-press a tile or select Display profiles to save a 60–100% frame per app. Uses legacy WindowManager overscan, not HDMI output scaling; some fullscreen apps ignore it.
## Install
Download the APK from the GitHub Actions build artifact and sideload it. In the Fire TV shell (no adb prefix):
```
pm grant nima.tv.classic android.permission.WRITE_SECURE_SETTINGS
am start -n nima.tv.classic/.Home
```
If the grant is rejected, the launcher still works but frame settings may not apply. Home activity restores the home profile on return. Profiles apply before opening apps via the launcher.
## Home
First test normal Home selection if available. If Amazon intercepts Home, enable Home button redirect in Nima settings and enable Nima TV Home and profiles under Accessibility (if supported). This is an event-based fallback, not a permanent replacement. It does not read screen contents. If unavailable, use a compatible existing launcher helper such as FTVLaunchX; do not disable Amazon's launcher without a verified alternative and recovery. Optional accessibility also applies saved profiles when those apps are opened outside the launcher.
## Recovery
In Nima Settings turn Home redirect OFF and disable the bridge in Accessibility. Restore previous frame margins from this device with `wm overscan 154,41,154,131`, or factory margins with `wm overscan reset`. No package is deleted or disabled by this app.
## Build
Android SDK platform 35 / build-tools 35.0.0 and JDK 17: `bash nima-classic/build.sh`. The local debug signing key is generated on first build; reuse it for updates. GitHub CI generates a new test key on each clean build; a later APK with a different key cannot update this installation directly. This is an untested first version until the build and device checks pass.
