# Privacy

KeepMirror runs locally on your Mac.

## Data collection

KeepMirror does not collect, upload, sell, or share personal data.

No analytics SDKs, tracking pixels, account system, or telemetry backend are used for core app functionality.

## Local data kept on device

KeepMirror stores preferences in local `UserDefaults`, such as:

- selected camera and microphone
- mirror size, quality, and flip setting
- capture format and countdown
- photo save-folder bookmark
- clipboard/finder post-capture preferences
- notch mode and hotkey configuration
- start-at-login preference

## Permission usage

- Camera: live preview and photo capture
- Microphone (optional): mic level meter only

KeepMirror does not transcribe, upload, or analyze microphone content remotely.

## Stats

Mirror opens, photo counts, streaks and achievements are stored in `UserDefaults` on your Mac. They are never sent anywhere.

## Network behavior

Core mirror and capture features do not require internet access.

The app checks GitHub for updates (Sparkle). It asks before it does this automatically, and you can turn it off in Settings. The request sends no system profile.

The project website asks the GitHub API for release links and download counts. Its camera demo runs only in your browser.

External links (for example GitHub links opened from About) use your default browser when you click them.
