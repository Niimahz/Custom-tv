# Permanent Home setup — Tank only

Reference: https://github.com/HokutoNoCode/FireTV-Stick-Basic-Debloat
Target: Fire OS 5.2.9.5, tank, build 288.6.8.8_user_688806320.

This is a separate, owner-controlled installation step, not a background root service. The APK already declares HOME and DEFAULT. Do not disable stock Home until the signed APK has been installed, launched successfully and ADB recovery is available.

1. Verify the exact build with adb shell getprop ro.build.fingerprint. Check device name with adb shell getprop ro.product.device. Stop if mismatched.
2. Install the APK using adb install -r and launch nima.tv.classic/.Home. Confirm remote navigation, settings, and app launching work. Grant WRITE_SECURE_SETTINGS if permitted.
3. Keep a verified privileged recovery route available. Consult the reference project's permanent custom launcher section for the two system components involved. Do not disable the entire Amazon launcher package. Use only a trusted, owner-authorized privileged session for system changes.
4. Press Home and choose Nima TV Classic, Always, if the system presents a chooser. Verify Home from an app, Settings, and Home after a reboot. Disable the optional accessibility Home redirect once direct Home works.
5. Recovery: the two stock components are com.amazon.tv.launcher/.ui.HomeActivity_vNext and com.amazon.firehomestarter. Restore their enabled states using the same authorized privileged environment if needed. Do not remove Nima TV until stock Home is working again.

Do not bulk disable packages. Keep Bluetooth, CEC, Wi-Fi, settings and Prime playback dependencies intact. Hiding an app from the launcher is distinct from disabling or removing the package. No device-level validation has been performed for Nima TV yet.
