# WaveDeck

Wi-Fi control and waterfall display for the Icom IC-705, on the iPad and the Mac.

WaveDeck is a SwiftUI app (iPad and Mac) that connects to an Icom IC-705 over Wi-Fi: band scope
and waterfall, Icom-style tuning, bands, modes, filters, receiver levels, S-meter,
receive audio, transmit (push to talk with microphone audio), and a keyboard map you
can customise.

![WaveDeck main window](doc/figures/fig14-interface.png)

The full user and technical manual, with figures, protocol descriptions and references, is in `doc/MANUAL.md`. A short overview deck is in `doc/WaveDeck-overview.pptx`; the figures are editable PowerPoint drawings in `doc/figures/figures.pptx` (source script in `doc/figures/source`).

## Using it

- **Connecting:** the button at the left of the top bar reads **Disconnected** (red) or
  **Connected** (green), and pressing it connects or disconnects. The **▾** arrow beside it opens the radio's IP
  address, network user ID and password (it opens by itself on first launch); Return in
  the password field connects. Status shows at the right of the bar while connecting or after
  an error. The volume is in the same bar. On a narrow window (an iPad upright, or sideways with
  the Packet panel open) the rows wrap onto more lines and the frequency shares a line only with
  the step and the mode, so nothing is cut off.
- **Bands:** tap a band button. The app returns to the frequency and mode you last used
  on that band (remembered between launches), or a sensible default the first time.
- **Tuning, Icom style:** tap a digit of the frequency to make it the tuning step; a
  small ▼ marks it. Then use − / + (hold to repeat) or drag up/down on the frequency.
  Like the radio's dial, tuning snaps to the step (14.074 350 + 1 kHz -> 14.075 000).
  Tap the spectrum or waterfall to tune there, rounded to the step (at most 1 kHz).
  The red line marks where the radio is tuned.
- **Keyboard** (Mac, or iPad with a keyboard): every command has a key, and you can
  change them with the keyboard button in the connection bar (click a command's key,
  then press the new one; modifiers allowed). Letters are case-sensitive, so `m` and `M`
  (Shift-m) are different keys. Defaults are vi-style
  (if you changed keys before, press *Reset to defaults* to get these):

  | Key | Command | Key | Command |
  |---|---|---|---|
  | l / h | selected digit up / down | k / j | digit selector left / right |
  | ↑ / ↓ | next band up / down | ← / → | narrower / wider span |
  | m / M | next / previous mode | f | next filter |
  | r / R | RIT on / off, clear | [ / ] | RIT offset down / up (10 Hz) |
  | b / n | noise blanker / noise reduction | g / d | AGC speed / DATA mode |
  | u | duplex SIMP / DUP− / DUP+ (FM, DV) | | |
  | ⇧↑ / ⇧↓ | volume up / down | . / , | reference level up / down |
  | c | centre / fixed scope | s | mute / unmute |
  | Space | push to talk (hold) | ⌘k | connect / disconnect |
  | p | pause / resume the scope display | | |
- **Pause:** the Pause button (or p) freezes the spectrum and waterfall so you can study
  them; the radio, audio, meters and tap-to-tune keep working. Press again, or tap the
  PAUSED badge, to resume.
- **More waterfall:** the sliders button in the connection bar hides the row of scope settings
  (remembered); a small pause button then sits on the spectrum. On a short screen (iPad
  sideways) the spectrum also shrinks so the waterfall keeps most of the height.
- **Frequency axis:** labels at round frequencies across the scope (e.g. every 50 kHz on
  a 300 kHz span), with matching faint grid lines on the spectrum.
- **Receiver:** the S-meter updates four times a second (green to S9, red above). The
  AF, RF and SQL sliders set audio gain, RF gain and squelch; FIL1–FIL3 choose the
  filter for the current mode, each drawn as its passband with its name across it (widest to
  narrowest; hover for the width, e.g. FM 15 / 10 / 7 kHz). Turning the knobs on the radio updates the sliders.
  **P.AMP** cycles OFF / P.AMP1 / P.AMP2 on HF and 6 m (on 2 m and 70 cm, where the radio
  has one preamp, it just switches it on or off), **ATT** switches the 20 dB attenuator, **AGC**
  cycles FAST / MID / SLOW, and **NB** / **NR** switch the noise blanker and noise
  reduction; **AN** / **MN** switch the auto and manual notch; lit buttons are on.
- **Receiver DSP:** **DSP** opens Twin PBT (PBT1 and PBT2, shown as offsets from centre;
  move together to shift the passband, apart to narrow it; **Centre** resets both), the manual
  notch position and width (WIDE / MID / NAR), and the NR and NB levels. Double-tap a value
  to centre it. The button reads **DSP\*** while the passband is shifted or narrowed.
- **RIT and DATA:** beside the frequency, **RIT** switches receive offset tuning, with
  − / + (10 Hz, hold to repeat) and **CLR**; the offset is shown in kHz as on the radio.
  **DATA** (next to the mode) selects USB-D, LSB-D etc. for FT8 and other digital modes.
- **VFO and split:** the **VFO** button in the tuning row opens **A** / **B**, **A=B**,
  **A↔B**, **SPLIT** and **UP 1** / **UP 5** (other VFO 1 or 5 kHz up, split on), and shows the
  other VFO's frequency. Its label reads `VFO A`, `SPLIT 14.205` or `MEM 12`. The radio can't
  say which VFO is selected, so A or B lights only once chosen here.
- **Memories and band stacking:** **MEM** (beside VFO) reads a group's 100 channels from the radio
  (**Read**, a few seconds), lists them with frequency, mode and name, recalls one with a tap
  (memory mode; **Back to VFO** returns), and **Store VFO** writes the VFO into a channel (asks
  before replacing one). **BSR** shows the radio's three band stacking registers for the
  current band; tap one to go there.
- **Repeaters (FM and DV):** a button beside DATA shows the duplex, offset and tone
  (e.g. `DUP− 0.600  T 91.5`). Click it to choose SIMP / DUP− / DUP+, the offset
  (0.1 to 7.6 MHz presets), TONE or TSQL, and the CTCSS tone (the IC-705's 48 tones).
- **Scope controls:** centre / fixed / scroll modes, span (±2.5 kHz to ±500 kHz, centre
  modes), reference level (±20 dB) and sweep speed are set on the radio. Floor, contrast
  and colours change only the app's display and are remembered; Floor also sets the bottom
  of the spectrum, which stretches the levels above it to fill the height.
- **Transmit:** switch **TX** on first (it starts off). Then hold **PTT** (or Space) to
  talk, or turn on **Latch** to press once to start and again to stop. PWR sets RF
  power, MIC sets microphone gain. While transmitting the frequency turns red, a red TX
  badge appears and the window gets a red frame; Po, SWR (red at 2:1 or more) and ALC replace the
  S-meter while transmitting, as on the radio. Safeguards: transmit stops after 3 minutes, when the app stops being
  the active app, when the connection drops, and before any disconnect; PTT off is
  sent twice in case one is lost. Check that your licence allows remote operation.
  VOX and CW break-in key the radio by itself, outside these safeguards.
- **CW keyer:** **CW** opens a text field sent by the radio's keyer (**Send** or Return;
  **Stop** stops at once), the last six texts as buttons, keying speed (6–48 WPM), pitch
  (300–900 Hz) and break-in (OFF / SEMI / FULL). Needs TX on, CW or CW-R, and break-in (or
  PTT); long text goes in 30-character pieces, `^AR` sends a prosign.
- **Transmit audio:** **AUDIO** opens COMP (with level 0–10), VOX (with gain) and MONI (with
  level). Supply voltage and current (Vd and Id) show under the radio's name in the connection
  bar, read once a second (red below 6.5 V).
- **Not yet tried on a radio:** the VFO / split, MEM / BSR, DSP, CW, AUDIO, Vd / Id and radio-GPS
  features above were written from Icom's IC-705 CI-V Reference Guide and are covered by unit
  tests only. Check a memory store, and the decoded GPS position against the radio's display,
  before relying on them.
- **Transmit audio quality:** the bar next to MIC shows the level being sent (green normal,
  yellow loud, red = the limiter is working, so turn MIC down). Audio is sent at a steady
  20 ms per packet from an 80 ms reserve, and peaks are limited smoothly at about -3 dBFS
  rather than clipped. When you release PTT the radio stays keyed
  for another 150 ms so the end of your last word is sent; safety stops release at once. On the radio set **SET > Connectors > MOD Input > WLAN MOD Level**
  so that ALC only just moves on voice peaks, and use a headset or a microphone close to
  your mouth rather than the built-in one. Check yourself with the radio's monitor into a
  dummy load, or on another receiver.
- **Packet / APRS (receive):** the radio-waves button in the connection bar opens the
  Packet screen: a separate window on the Mac (move it beside the main window to keep
  the scope in view), or a panel at the right on the iPad. Switch on **Decode packet** and tune to 145.175 MHz FM (Australian APRS)
  with the squelch fully open. Frames appear under **Monitor**, APRS stations under
  **Stations** and on the **Map**. Decoding carries on while the screen is closed. The
  top row also counts received audio packets lost on Wi-Fi or arriving too late (orange if
  any): received audio is put back in sequence order (waiting up to 240 ms for a re-sent
  packet) and a packet that never comes is replaced by silence, so a loss shows up here rather than silently corrupting a packet.
- **APRS beacon (transmit):** on the **Beacon** tab enter your call sign (e.g. `VK2APL-7`),
  symbol, comment and path (default `WIDE1-1,WIDE2-1`). **Position from** chooses the radio's
  GPS (CI-V 23 00, read every 10 s; switch on GPS > GPS Set > GPS Select on the radio), the iPad's
  (or Mac's) location, or a fixed position in decimal degrees. **Send beacon now** sends one;
  **Beacon every …** (30 s to 1 h; under 10 min is for testing) repeats, and is always off at launch. Packets go out
  only with **TX** on, after waiting for a clear channel (p-persistent CSMA, decoding must
  be on to hear other stations), with a 300 ms TX delay of flags. Sent frames show in the
  Monitor marked *sent*. Set WLAN MOD Level for about 3 kHz deviation.
- **APRS messages:** the **Messages** tab lists conversations; unread counts show on the
  Packet button. Messages to your call sign (from the Beacon tab) are acknowledged
  automatically (repeats are acked again but shown once). Type a call sign and **Open** to
  start a conversation; messages (up to 67 characters) are numbered and resent after 30,
  60, 120 and 240 s until acknowledged, and show *sending*, *delivered ✓*, *rejected* or
  *not acknowledged* (with **Send again**). Messages are kept between launches.
- **Audio recording:** **Record audio** on the Packet screen saves the received audio as
  16-bit mono WAV at the receive rate (`WaveDeck-20261214-091500-145.175MHz-FM.wav`, about
  2 MB a minute at 16 kHz, up to an hour). Under **Recordings** each file can be decoded again, shared, or
  deleted; on the iPad they are also in Files > On My iPad > WaveDeck > Recordings, and on
  the Mac the folder button shows the file in the Finder (they live in
  `~/Library/Containers/<bundle id>/Data/Documents/Recordings`).
- **Reconnect:** if the connection drops after it has worked, the app reconnects by
  itself (after 2, 4, 8, 16 then every 30 s). A first connection that fails (at launch or
  from the button) is retried up to 4 times, unless the user ID or password is wrong. On
  iPad it releases the radio when sent to the background and reconnects on return; on the
  Mac it releases the radio when the app quits, so the next launch connects straight away.
  Closing the main window on the Mac closes the Packet window and quits.
- **Audio:** receive audio plays automatically; use the speaker button to mute and the
  slider for volume. It is 16 kHz 16-bit audio by default; clear **High-quality audio**
  in the connection pop-up for 8 kHz, which halves the Wi-Fi traffic (from the next
  connection). Transmit audio is always 8 kHz.

## Repository layout

```
app/                 the application
  WaveDeck.xcodeproj   Xcode project (one multiplatform target)
  WaveDeck/            Swift source: App, Transport, CIV, Radio, Packet, GUI
  WaveDeckTests/       unit tests
  Info.plist           permission texts
  scripts/             layer and bracket checks
doc/                 manual, overview deck, figures and their source
aprs-tests/          APRS decoder tests: C copy of the receiver, experiments, results
LICENSE              MIT License for WaveDeck
LICENSES/            third-party licence texts
README.md
```

## Architecture

Four layers, plus the Packet layer beside them. Each uses only the layer directly below it,
through one small interface.

```
 GUI/         SwiftUI views, RadioStore, ScopeModel          what you see
   │  RadioController  (methods, RigState, scope sweeps)
 Radio/       command queue, polling, RigState, RigProfile   what the radio is doing
   │  CIVCodec  (RadioCommand -> bytes, bytes -> RadioMessage)
 CIV/         CI-V frames and their meaning, no state        what the bytes mean
   │  RadioLink  (connect, send CI-V bytes, receive CI-V bytes)
 Transport/   Icom Wi-Fi protocol over UDP                   how the bytes travel

 Packet/      software TNC and APRS decoder, beside the stack: audio samples in,
              frames and reports out; used by the GUI, uses nothing
```

| Layer | Public interface | Does not know about |
|---|---|---|
| Transport | `RadioLink` (implemented by `IcomNetworkLink`) | what CI-V bytes mean |
| CIV codec | `CIVCodec`, `RadioCommand`, `RadioMessage` | networking, state, threads |
| Radio control | `RadioController`, `RigState`, `RigProfile` | Wi-Fi or packets, SwiftUI |
| GUI | `ContentView` | packets, CI-V bytes, the command queue |

`GUI/RadioStore.swift` is the one place the layers are wired together:
`RadioController(link: IcomNetworkLink(...), profile: .ic705)`. A Bluetooth or USB
link would be another `RadioLink`; another Icom radio would be another `RigProfile`.

Plain value types in `CIV/RadioTypes.swift` (`OperatingMode`, `ScopeMode`) are shared
vocabulary and may be used by any layer above CIV.

**Quick syntax check:** `python3 app/scripts/check-brackets.py` finds unbalanced brackets in
any Swift file without needing Xcode.

**Check the boundaries:** `sh app/scripts/check-layers.sh` reports any file that reaches
past the layer below it. The layers share one build target (so the code still drops
into Swift Playgrounds), so this script is what enforces the rules.

**APRS decoder tests:** `aprs-tests` holds a C copy of the APRS receiver
(`aprs-tests/c/packet-bench.c`) that decodes a 26-minute recording in seconds, an experiment
tool (`packet-lab.c`: repair variants, frame-by-frame comparison with Dire Wolf),
the scripts that run them on the WA8LMF TNC Test CD, and the results. `sh
aprs-tests/scripts/run-tnc-test.sh <folder>` compares WaveDeck with Dire Wolf's `atest` if
installed. On Track 2 at 16 kHz WaveDeck decodes 1019 frames against Dire Wolf's 996 (`-P A+`)
and 1014 (`-P A+ -F 1`, with its repair of single bits); see `aprs-tests/README.md` and manual
Section 5.6.4.

**Threading:** the transport runs on its own background queue. `RadioController`,
`CommandQueue`, `RadioStore` and `ScopeModel` are `@MainActor`; `RadioController`
moves incoming data onto the main thread in arrival order. Callbacks that cross
threads are `@Sendable`, so the code is valid under Swift 6 checking.

### Files

Paths are relative to `app/WaveDeck`.

**Transport/**
| File | Contents |
|---|---|
| `RadioLink.swift` | The interface the layers above use (CI-V and audio channels) |
| `Icom/IcomNetworkLink.swift` | Login, token, stream request, CI-V stream |
| `Icom/IcomUDPStream.swift` | One UDP stream: handshake, pings, idles, re-sends |
| `Icom/IcomPacketLayout.swift` | Every packet size, type code and field offset |
| `Icom/IcomPacketBuilder.swift`, `Icom/IcomPacketParser.swift` | Pure functions to build and read packets |
| `Icom/IcomPasscode.swift` | Username/password encoding |
| `Icom/TransmitPacer.swift` | Sends transmit audio at a steady 20 ms per packet |
| `Icom/AudioReorderBuffer.swift` | Puts received audio back in sequence order; fills lost packets with silence |
| `Icom/IcomAudioPCM.swift` | Samples to and from 16-bit PCM |
| `Bytes.swift` | Byte helpers, timer helper |

**CIV/**
| File | Contents |
|---|---|
| `CIVCodec.swift` | Encode commands, decode messages, match replies |
| `RadioCommand.swift` | Everything the app can ask the radio |
| `RadioMessage.swift` | Everything the app understands from the radio |
| `RadioTypes.swift` | `OperatingMode`, levels, meters, functions, `ScopeWavePart`, VFO, CW text, GPS position, memory and band stack entries |
| `CIVCode.swift` | Raw command codes; BCD helpers |
| `CIVFrame.swift` | Frame type and reassembly |

**Radio/**
| File | Contents |
|---|---|
| `RadioController.swift` | Connect, tune, modes, levels, scope settings, VFOs and split, memories, band stacking, CW, GPS, transmit with safeguards |
| `CommandQueue.swift` | One command at a time; waits for each reply |
| `RigState.swift` | What we know about the radio |
| `RigProfile.swift` | Facts about each radio (address, modes, bands, filters, scope, MOD Input items, timing); chosen at login by model name |
| `Band.swift` | Band list and per-band memory of frequency and mode |
| `SMeter.swift` | Meter calibration (`MeterScale`) and S-meter labels |
| `AudioBlock.swift` | Audio blocks passed between the GUI and the controller |
| `ScopeAssembler.swift` | Joins scope parts into sweeps |
| `Cycling.swift` | Next item in a list, wrapping round (modes, filters, AGC, ...) |

**Packet/** (the software TNC)
| File | Contents |
|---|---|
| `PacketReceiver.swift` | Audio in, AX.25 frames out: two receive chains, one band-passed, each with nine slicers (space-tone gain −3 to +9 dB) |
| `BandPassFilter.swift` | 900 to 2500 Hz FIR filter for the second chain |
| `AFSKDemodulator.swift` | Bell 202 tone correlators with twist correction; `BitClock` (PLL) |
| `HDLC.swift` | Flags, bit stuffing, FCS (CRC-16/X-25); decoder (with busy-channel detection), encoder, and repair of frames with one or two wrong tones |
| `AX25Frame.swift` | Addresses, control, PID, information; monitor text |
| `AFSKModulator.swift` | Frame to AFSK audio for transmit (and test signals); TX delay flags |
| `APRS.swift` | APRS decoding (plain, compressed and Mic-E positions, objects, items, messages, status) and encoding (positions, messages, acknowledgements) |

**GUI/**
| File | Contents |
|---|---|
| `RadioStore.swift` | Owns the controller; publishes `RigState`; reconnect; transmit and microphone |
| `PasswordStore.swift` | Keychain storage for the radio password |
| `ScopeModel.swift` | Spectrum, waterfall image, band edges, waterfall floor/contrast/colours |
| `ContentView.swift` | Screen layout |
| `FrequencyDisplay.swift` | Icom-style frequency readout: tap a digit for the step, drag to tune |
| `ConnectionBar.swift`, `TuningPanel.swift`, `BandBar.swift`, `ReceiverPanel.swift`, `FilterWidthPicker.swift`, `TransmitPanel.swift`, `ScopeControlBar.swift`, `ScopePanel.swift` | Panels (`ScopePanel` handles tap-to-tune) |
| `FlowRow.swift` | Wrapping row layout used by the panels, and the narrow-window setting (below 1000 points) |
| `RepeaterControl.swift`, `VFOControl.swift`, `ReceiverDSPControl.swift`, `MemoryControl.swift`, `CWControl.swift` | Popovers: repeater, VFO and split, Twin PBT / notch / NR / NB, MEM and BSR, CW keyer and transmit audio |
| `KeyMap.swift`, `KeyMapView.swift` | Keyboard commands, saved key assignments, and the settings sheet |
| `MicrophoneCapture.swift` | Microphone to 8 kHz mono while transmitting |
| `AudioPlayer.swift` | Plays received audio with a short jitter buffer |
| `SpectrumView.swift`, `WaterfallView.swift`, `WaterfallRenderer.swift` | Scope drawing |
| `FrequencyScale.swift`, `FrequencyTicks.swift` | Frequency axis labels and grid lines |
| `PacketModel.swift`, `PacketView.swift` | Packet decoding, heard frames and stations, CSMA send queue, APRS beacon; the Packet screen |
| `LocationProvider.swift` | This device's position for beacons (Core Location) |
| `MessageCenter.swift`, `MessagesView.swift` | APRS messaging: acknowledgements, retries, conversations; the Messages tab and unread badge |
| `AudioRecorder.swift` | Records received audio to WAV; `WAVFile` reader and writer |
| `RadioChoice.swift` | Picker bindings for radio settings (never nil, only real changes sent) |

## Common changes

**Add a radio feature.** The scope reference level is a complete worked example:
1. `CIV/CIVCode.swift`: the code (`scopeRef = [0x27, 0x19]`).
2. `CIV/RadioCommand.swift`: `readScopeRef` / `setScopeRef(dB:)` and their replies.
3. `CIV/RadioMessage.swift`: `scopeRef(dB:)`.
4. `CIV/CIVCodec.swift`: encoded in `body(for:)`, decoded in `decodeScopeSetting(_:)`.
5. `Radio/RigState.swift`: `scope.refDB`.
6. `Radio/RadioController.swift`: `setScopeRef(_:)`, and `handle(_:)` updates the state.
7. `GUI/ScopeControlBar.swift`: the Ref stepper.
8. `app/WaveDeckTests/CIVCodecTests.swift`: a test for the bytes.

**Add a keyboard command:** a case in `KeyCommand` (`GUI/KeyMap.swift`) and its row in
`spec` (title, group, default key, repeats), then one line in `ContentView.perform(_:)`.

Replies the codec does not decode yet are ignored; set `logPackets` in
`IcomNetworkLink.Settings` to see what the radio sends.

**Another Icom radio:** add a `RigProfile` (CI-V address, modes, bands, filter widths,
preamps, scope size, the MOD Input menu items and the value that selects network audio)
and list it in `RigProfile.all`. At login the profile is chosen from the radio's
transceiver ID (CI-V `19 00`, which names the model whatever the owner has renamed it to),
with the reported name or CI-V address as a first guess. The detected model is shown at
the top right; a radio without a profile gets the IC-705 profile and an orange warning
there. An **IC-9700** profile exists (from Icom's CI-V guide) but has not been tested with
a radio yet. For it WaveDeck selects the main band (the one that transmits) and its scope at
login, offers a "use main band" button if the sub band is chosen on the radio, warns about
satellite mode, converts Po to watts with each band's maximum (100 / 75 / 10 W), and leaves
an external preamp as it is.

**Change the look:** colours in `WaterfallPalette`, layout in `ContentView`, default
tuning step in `RigProfile.defaultTuningStep`.

**Packet logging:** set `logPackets = true` in `IcomNetworkLink.Settings` to print every
packet (except keepalives and audio) to the console when diagnosing a connection.

**Transmit logging:** set `logTransmitDetails` in `RadioController` (PTT replies and the
Po / SWR / ALC meters) and `logTransmitAudio` in `IcomNetworkLink` (microphone rate and
level once a second) to `true` to print transmit diagnostics. Both are off by default.

**Change network details:** `IcomNetworkLink.Settings` (ports, client name, audio
options); timing at the top of `IcomUDPStream`; polling and reply timeout in `RigProfile`.

## Radio setup (IC-705)

1. **MENU > SET > WLAN Set**: turn WLAN on and join your Wi-Fi network (Station),
   or use the radio's Access Point and join it from the iPad.
2. **WLAN Set > Remote Settings**: Network Control **ON**; set Network User1 ID and
   password; leave ports at **50001 / 50002 / 50003**.
   Leave **Internet Access Line** at the default **FTTH**.
3. **SET > Connectors > CI-V**: address at the default **A4h**.
4. **SET > Connectors > MOD Input**: set **DATA OFF MOD** (voice modes) and **DATA MOD**
   (data modes) to **WLAN**, or press **Use WLAN audio** in the app when it warns.
   Otherwise the radio keys up but transmits its own microphone, not the app's audio.
5. Note the radio's IP address.
6. Close wfview, RS-BA1, SDR-Control and similar apps: only one network client can connect at a time.

**Login tips:** the user ID and password are at most 16 plain ASCII characters, and
leading/trailing spaces are ignored. If the radio refuses or ignores a login (it can do
this briefly after a session ended uncleanly, e.g. when the app is stopped from Xcode),
the app retries up to 3 times. With *Remember password* on, the password is kept in the Keychain
for that radio address and user ID, and with *Connect automatically at launch* on (the default) the app
connects at launch with the last address, user ID and password. The console shows the length of what was sent
(never the password itself), which reveals stray characters.

**Wi-Fi quality matters.** The IC-705's Wi-Fi is 2.4 GHz only and not very strong. The
app re-sends lost packets and re-sends the login, but a weak link still costs time. For
the most reliable connection keep the radio close to the access point, or use the
radio's own Access Point mode and join it directly from the iPad or Mac. On your own
router, a 20 MHz channel width and channel 1, 6 or 11 help, and rebooting the radio
sometimes clears a connection that will not come up (tips from kappanhang). A steady
count of retransmission requests is normal; audio gaps mean packets were actually lost.
The radio's GPS NMEA stream is not carried over the network; WaveDeck reads the position with CI-V 23 00 instead.

## Build and run

### Get the code from GitHub

The project lives in the `app` folder of [github.com/phwl/wavedeck](https://github.com/phwl/wavedeck) (branch `main`).

- **Download:** on the repository page click **Code ▸ Download ZIP**, then double-click the
  zip in Finder.
- **Or clone** (lets you pull updates later):
  ```
  git clone https://github.com/phwl/wavedeck.git
  ```
  or in Xcode use **Source Control ▸ Clone…** and paste the address.

Then open `wavedeck/app/WaveDeck.xcodeproj` and continue below.

### Xcode (Mac): iPad, iPad simulator or native Mac app

1. Open `app/WaveDeck.xcodeproj` in Xcode 16 or later.
2. Target **WaveDeck** > Signing & Capabilities: choose your team (a free Apple ID
   is enough for your own devices; change the bundle ID if Xcode asks).
3. Pick a run destination:
   - **your iPad** (iPadOS 17+, connected by cable or on the same network), or
   - **My Mac** (macOS 14+): the same code runs as a native Mac app.
4. Allow **Local Network** access when asked, then enter the radio IP, Network User ID
   and password and tap **Connect**.

**Installing on the iPad (first time only):**
- In the destination menu at the top of Xcode pick **your iPad by name** (under iOS
  Devices), not "My Mac" or "My Mac (Designed for iPad)", or the app runs on the Mac.
  If the iPad is missing, install the iOS platform in Xcode > Settings > Components.
- Turn on **Settings > Privacy & Security > Developer Mode** on the iPad (it appears after
  the iPad has been connected to Xcode once); the iPad restarts.
- If the iPad says **Untrusted Developer**: Settings > General > VPN & Device Management >
  your Apple ID under Developer App > **Trust**. The iPad needs internet for this, so join
  your normal Wi-Fi, not the radio's access point.
- After that the app runs on the iPad by itself, without the Mac. With a free Apple ID it
  expires after 7 days; press ⌘R again to reinstall. Window > Devices and Simulators >
  *Connect via network* lets later builds go over Wi-Fi instead of the cable.

The Mac build runs sandboxed with network access and microphone input enabled
(build settings `ENABLE_APP_SANDBOX`, `ENABLE_*_NETWORK_CONNECTIONS`,
`ENABLE_RESOURCE_ACCESS_AUDIO_INPUT`). Microphone permission is asked the first time
you press PTT.

**Tests:** press ⌘U (Product > Test). The `WaveDeckTests` target checks the codec,
packet layouts, password encoding, tuning, meters, axis ticks and key bindings, using
real packets from the radio where possible. It needs no radio. If Xcode says the scheme
has no tests, use Product > Scheme > Edit Scheme > Test and add `WaveDeckTests`.

### Swift Playgrounds (iPad or Mac), no Xcode needed

The sources build in both Swift 5 and Swift 6 language modes, so they drop into an
app playground unchanged.

1. In Swift Playgrounds, create a new **App**.
2. Delete the template's `ContentView.swift` and `MyApp.swift`.
3. Add every `.swift` file from the `App`, `Transport`, `CIV`, `Radio`, `Packet` and `GUI` folders inside `app/WaveDeck`
   (you can recreate the folders in the sidebar to keep the layers apart).
4. **App Settings > Capabilities > ＋**: add **Local Network** and **Microphone**. On a
   Mac also add **Network Connections (macOS)**, outgoing and incoming.
5. Run, and allow local network access when asked.

`Info.plist`, the `.xcodeproj`, `WaveDeckTests` and `scripts` are only for Xcode;
Swift Playgrounds ignores them.

## How it was made

WaveDeck, its tests, this README, the manual, the figures and the overview deck were
written by **Claude Opus 5.5** (Anthropic) at the author's direction, in one day
(13 December 2026, from the first request at about 3 pm to the first QSO on an iPad at about
10.30 pm Sydney time). The author set the requirements,
built every version in Xcode and tested it on an IC-705; Claude had no Swift compiler or
radio, so faults were diagnosed from the console logs and screenshots the author supplied.

## Supported radios

Only the **IC-705** is supported at the moment. It has been tested on the **iPad** (iPadOS)
and on the **Mac** (macOS), with the radio both on an existing Wi-Fi network (Station) and as
an Access Point. Any Icom radio with the built-in
RS-BA1 network server speaks the same protocol and should work once a radio profile
(`Radio/RigProfile.swift`: CI-V address, bands, scope width, command differences) is added:

| Connection | Radios |
|---|---|
| Built-in Wi-Fi | IC-705 (supported) |
| Ethernet LAN, reached over Wi-Fi through your router | IC-7610, IC-9700, IC-7760, IC-7850, IC-7851, IC-905 (recent firmware), IC-7800 (firmware 3.00+), IC-7700 (firmware 2.00+) |

Each profile needs the radio's CI-V address, its own menu-command numbers (the `1A 05`
commands differ by model, so the IC-705 ones must never be sent to another radio), its scope
width and main/sub handling, and testing by an owner with console logs. Manual Section 10
lists the differences. Reports from owners of these radios are welcome (see Contact below).

## Licence

WaveDeck is released under the **MIT License**, the same licence as kappanhang. See
[`LICENSE`](LICENSE). Copyright (c) 2026 Philip VK2APL.

## Contact

Philip VK2APL, [philip.vk2apl@gmail.com](mailto:philip.vk2apl@gmail.com)

## Acknowledgements and licences

WaveDeck is an independent implementation written in Swift. It contains no program code from
wfview or kappanhang, but both projects made it possible:

- **[wfview](https://gitlab.com/eliggett/wfview)** (GPLv3) was used as the reference for the
  RS-BA1 network protocol (packet layouts, field offsets, the connection sequence) and for
  IC-705 facts in its `rigs/IC-705.rig` file (CI-V command list, CTCSS tones, S-meter
  calibration points). Icom does not publish this protocol; the wfview developers worked it out.
- **[kappanhang](https://github.com/nonoo/kappanhang)** (MIT) is the source of the 95-entry
  table Icom uses to encode the user ID and password at login
  (`Transport/Icom/IcomPasscode.swift`), used under the MIT License, Copyright (c) 2020
  Norbert Varga HA2NON and Akos Marton ES1AKOS; kappanhang credits the passcode algorithm
  to W6EL. The licence text is in
  `LICENSES/kappanhang-MIT.txt`.

Many thanks to both teams.

## Protocol notes

Packet layouts and the connection sequence were checked against the wfview source
(`include/packettypes.h`, `src/radio/icomudp*.cpp`, `src/radio/icomcommander.cpp`,
`rigs/IC-705.rig`). Icom does not document this protocol. Over the network the IC-705
sends each 475-point sweep as a single `27 00` message, amplitude 0–160.
