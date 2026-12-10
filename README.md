# backdrop_filter_repro

Minimal reproduction for the memory cost of a full-window `BackdropFilter` on
Impeller (OpenGLESSDF) on Windows.

## Environment used

- Flutter 3.47.8 (`user-branch`), engine `cf636b1dfb`, Dart 3.13.7
- Windows 10 22H2 (19045), Intel UHD Graphics 630, 1920x1200, system DPI 96
- Profile mode, 1000x650 window
- Engine log: `Using the Impeller rendering backend (OpenGLESSDF).`

## Run

Impeller (default):

```bash
flutter run -d windows --profile
```

Skia (control):

```bash
flutter run -d windows --profile --no-enable-impeller
```

You can also run the prebuilt profile binary directly:

```text
build\windows\x64\runner\Profile\backdrop_filter_repro.exe
```

## Steps

1. Note the PID/RSS shown in the window, or use Task Manager (private working set).
2. Click **Open blurred dialog (repro)**, wait for the 200 ms transition, then
   record memory. Close the dialog and record again.
3. Repeat with **Open plain dialog (control)**.
4. Repeat with **Open blurred + nested glass (settings case)**.
5. Repeat steps 1-4 with the Skia command.

The RSS display in the main window pauses while a dialog is open, so the
reproduction does not schedule extra frames during measurement.

## Measured (profile, 1000x650 window)

- Impeller (OpenGLESSDF): 120 MB baseline -> 280 MB with the blurred dialog open
  (**+160 MB**). After closing the dialog, memory falls back to ~146 MB, so
  ~26 MB remains retained above the baseline.
- Skia (`--no-enable-impeller`): 86 MB -> 120 MB (**+34 MB**).
- The nested glass card adds a further increment in the original app.
- The dialog panel is an opaque gradient, so the blur is only visible around the
  panel. This matches the app behavior that exposed the issue.
