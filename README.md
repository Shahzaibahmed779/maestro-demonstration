# Android shopping demo with Maestro

This demo includes [4 Maestro flows](.maestro/flows/) for Sauce Labs My Demo App.

- **GitHub Actions** — [Run the tests on GitHub](#run-on-github-actions) without installing anything locally.
- **Windows** — On the repository page, select **Code > Download ZIP**, extract the ZIP and open PowerShell in the folder containing `run-test.ps1`.

## Install the tools on Windows

1. **Java 21** — Run the [Temurin JDK 21 installer](https://adoptium.net/temurin/releases/?os=windows&package=jdk&version=21) (`.msi`). Select both `JAVA_HOME` and `Add to PATH`.
2. **Android SDK Platform-Tools** — [Download the Windows ZIP](https://developer.android.com/tools/releases/platform-tools), extract it and add the folder containing `adb.exe` to `Path`.
3. **Maestro CLI** — Download [maestro.zip](https://github.com/mobile-dev-inc/maestro/releases/latest/download/maestro.zip) or find it under **Assets** on [GitHub Releases](https://github.com/mobile-dev-inc/Maestro/releases/latest). Extract it and add the `bin` folder containing `maestro.bat` to `Path`.

In Windows, search for **Edit environment variables for your account** and use **Path > Edit > New** for each folder. Reopen PowerShell and run `java -version`, `adb version` and `maestro --version`.

If you don't already have Node.js, install [Node.js LTS](https://nodejs.org/en/download). From the project folder, run `npm ci` once to install the local Allure CLI used by the runner, even if Allure is installed globally.

## Download and verify the APK

Save the [Sauce Labs My Demo App 2.3.0 APK](https://github.com/saucelabs/my-demo-app-android/releases/download/2.3.0/mda-2.3.0-27.apk) in **Downloads**. Before installing it on either device, run this PowerShell check against the [published SHA-256 checksum](https://github.com/saucelabs/my-demo-app-android/releases/expanded_assets/2.3.0).

```powershell
$apk = Join-Path $HOME 'Downloads\mda-2.3.0-27.apk'
$expected = 'bd3a3d6f2d50e076b2701ed2cc6a0ca82157b40a7033cf5be9f5d084b6591ec8'
if ((Get-FileHash -LiteralPath $apk -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expected) {
    throw 'Checksum mismatch. Download the APK again and repeat this check.'
} else {
    'APK checksum verified.'
}
```

Continue only when you see `APK checksum verified.`

## Connect your device

- **Emulator** — Open [Android Studio](https://developer.android.com/studio), select **More Actions > Virtual Device Manager** and start a virtual device. Create one if needed.
- **Phone** — Enable [USB debugging](https://developer.android.com/studio/debug/dev-options) in Developer options, connect the phone via USB and approve the debugging prompt.

Run `adb devices` in PowerShell. Copy the serial from the row marked `device` for your phone or emulator. You'll use it in `.env`.

## Install the APK

**Emulator** — Drag the verified APK from **Downloads** onto the running emulator.

**Phone** — In the same PowerShell window you used for verification, run these commands and paste your phone's serial when prompted.

```powershell
$serial = Read-Host 'Paste the phone serial from adb devices'
adb -s $serial install $apk
```

## Configure and run the tests

From the project folder, run `Copy-Item .env.example .env` if `.env` is missing. In `.env`, set `EMULATOR_ID` (for example, `EMULATOR_ID=emulator-5554`) or `PHONE_ID` to your device serial.

The WebView test needs internet access to load https://www.selenium.dev. Login uses the demo account built into the app.

To run all tests, choose the command for your device.

```powershell
.\run-test.ps1 emulator
.\run-test.ps1 phone
```

To run one test, use `-Device` to select the emulator or phone and `-Flow` to specify a flow name. Run `.\run-test.ps1 -List` to see the available names.

```powershell
.\run-test.ps1 -Device emulator -Flow cart-total
```

## Run on GitHub Actions

1. Open **Actions > Android Maestro > Run workflow** on the default branch.
2. Choose `all` or one test and click **Run workflow**. GitHub starts an Android 14 emulator, verifies and installs the APK, and runs the same PowerShell script. No `.env`, connected phone or repository secrets are needed.
3. Open the completed run and download **maestro-reports-…** under **Artifacts**. Extract the ZIP before opening either report. Reports and screenshots are kept for seven days, including those produced by failed tests.

## View the reports

The runner automatically generates both reports for a single test or the full suite and prints their paths under `artifacts/runs/<device>-<timestamp>/`.

- Open `report.html` and select **Open detailed report** for the steps, timings and any failure screenshots. Keep the `details/` folder beside the summary when sharing it.
- Open `allure-report/index.html` for the Allure dashboard. This file can be shared on its own.

For local troubleshooting, open `maestro.html` or inspect the raw results in `allure-results/`. The GitHub Actions ZIP excludes both.
