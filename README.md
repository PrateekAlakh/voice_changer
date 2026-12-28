# AlterEgo

AlterEgo is a real-time voice changer for Apple Silicon Macs. Try a voice through headphones, route it into a call, or record one phrase and switch effects while it plays. All processing runs locally with Swift, AppKit and AVFoundation. No account, ads, paid API or model download is required.

![AlterEgo Live voice with four presets and audio routing controls](studio-preview.png)

## Build and open

The build targets macOS 14 or later on Apple Silicon. Install Apple's Command Line Tools with `xcode-select --install` if you don't already have Swift and Git. The app has been tested on macOS 27.2.1.

```sh
git clone https://github.com/PrateekAlakh/voice_changer.git
cd voice_changer
bash build.sh
open AlterEgo.app
```

The build creates a locally signed app in the repository. To launch it from Finder, drag it to Applications. To keep an Applications entry pointing to your development build instead, run the following from the repository if the destination is unused.

```sh
mkdir -p "$HOME/Applications"
ln -s "$PWD/AlterEgo.app" "$HOME/Applications/AlterEgo.app"
```

Keep the project folder in place if you use the link. Quit AlterEgo before rebuilding, then reopen it to load changes.

## Try a voice

Select your microphone in **System Settings → Sound → Input**. AlterEgo follows the system input. Allow microphone access when prompted. If you previously denied access, check **System Settings → Privacy & Security → Microphone**.

| Preset | Sound |
| --- | --- |
| Feminine | Higher pitch with brighter vocal tone |
| Deep | Lower pitch and warmer tone |
| Vigilante | Low, gritty growl with saturation |
| Songbird | High pitch with a rapid trill |

**Pitch** changes pitch in semitones. **Brightness** adjusts bass and treble. **Resonance** adjusts two EQ bands. These are signal-processing effects. They do not clone voices or independently shift formants.

Choose **Save** to remember the current slider values for that preset on this Mac. **Reset** removes the saved customization and restores its defaults.

## Record once and compare

![Record and Play showing two take slots, Original and Modified controls, and the timeline](record-preview.png)

1. Open **Record & Play** and choose **Record take**. Speak a short phrase and press **Stop**, or let the recording stop at 15 seconds.
2. Choose a take and press **Play**. Playback uses the Mac's system output. Check its volume first.
3. Switch between **Original** and **Modified** while listening. Click another voice card to apply it to the same recording at the current position.
4. Drag the timeline to seek, use **Loop** to repeat the entire take, or pause and resume. The waveform represents the original audio.
5. Adjust the sliders while listening. The original stays unchanged.

The app keeps the last two original mono recordings in memory. A third take replaces the oldest. **Clear** removes both takes. Quitting also discards them. Saving a preset saves slider values only.

## Live voice

1. Connect headphones and start at low volume to avoid speaker feedback.
2. Open **Live voice**, select a preset, choose your headphones under **Audio routing**, then click **Start voice**.
3. Switch presets or adjust sliders while speaking. **Mute** silences AlterEgo's output. **Stop** ends processing and unlocks navigation and output selection.

The display estimates local delay from audio timestamps and pitch processing. It does not measure the full acoustic round trip or network delay. Device and Bluetooth buffering can change the result.

### Optional call routing

AlterEgo does not include a virtual microphone. To try routing with the free [BlackHole 2ch driver](https://www.existential.audio/blackhole/), install the driver and refresh the output list. Keep the Mac's input set to your physical microphone.

| Where | Select |
| --- | --- |
| AlterEgo output | BlackHole 2ch |
| Call app microphone | BlackHole 2ch |
| Call app speakers | Headphones |

Start the voice before joining. Verify the call app's microphone selection and run a test call first. Muting AlterEgo cannot silence a physical microphone selected directly in the call app. This setup requires a separate microphone selector. Google Meet and WhatsApp compatibility have not been verified end to end.

## Development checks

After building, run `bash Tests/run.sh` for synthetic pitch, playback, original preservation and UI checks. These checks use no microphone. The UI test renders previews in a temporary directory.

For optional hardware tests, quit the app and run one command at a time from the project root. Both request microphone access and mute app output. The recording test briefly captures a take in memory and checks playback signal levels. Neither test evaluates perceived voice quality.

```sh
open -n -W AlterEgo.app --args --record-check
open -n -W AlterEgo.app --args --live-check
```

The live check expects MacBook Air Speakers and tests the first two presets. Hardware checks print their results to the app's standard output. To collect the results, add `--stdout "$TMPDIR/alterego-check.log"` before `AlterEgo.app` and inspect that file for `PASS`.
