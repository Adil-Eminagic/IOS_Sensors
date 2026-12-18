# Sensor Atlas

A Flutter sensor viewer for iOS and Android. The hamburger button opens the navigation drawer. The app starts in **Simulation** with one minute of generated history. Switch to **Device** in the drawer to use platform sensors. An Android emulator can supply virtual device readings. The Device label identifies the platform API and does not prove physical hardware is present.

## Windows

From this directory, run the following in PowerShell.

```powershell
flutter pub get
flutter emulators --launch Medium_Phone_API_36.1
flutter devices
flutter run -d emulator-5554
```

Wait for Android to boot and use the ID printed by flutter devices if it differs. Skip the launch command if the emulator is running. In Android Emulator, use Extended controls to change virtual sensor values or location when supported.

## iPhone

On a Mac with Flutter and Xcode, run flutter pub get, open ios/Runner.xcworkspace, select a signing team and a unique bundle identifier, then run on a connected iPhone. The project includes motion and foreground location usage descriptions. GPS permission is requested in the device GPS view. Test on physical hardware for actual measurements.

## Measurements

- The barometer uses hPa. The dial centers on the nearest 100 hPa. The plot scales to the selected time window.
- Tap an axis or GPS field to change the plotted series. Min, average and max describe the visible samples. Switching instruments clears the live history.
- The app requests 100 ms sampling for motion, magnetic field and pressure. Hardware and OS delivery rates vary. GPS updates arrive independently. Timestamps are UTC app receipt times. IMU rows pair acceleration including gravity with the latest angular velocity. They are not synchronized flight telemetry.
- **CSV** saves and shares the visible window for all channels of the current instrument. **Record** captures the current reading and subsequent updates until Stop or app suspension. Keep the app open. Long sessions are written to disk. Reopening a graph loads that file into memory.
- Open the folder to review, share or delete local sessions. Tap the chart icon to expand a saved graph. GPS files include coordinates. Check the source column before analysis.
- In Excel, import through Data > From Text/CSV with UTF-8, comma delimiter and a decimal point locale. The header contains units. Simulation data is synthetic.

## Checks

```powershell
flutter analyze
flutter test
flutter build apk --debug
```
