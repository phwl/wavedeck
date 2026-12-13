# IC-705 Scope (iPad)

A SwiftUI app (iPad and Mac) that connects to an Icom IC-705 over Wi-Fi. It shows the
frequency and mode, lets you change band, mode and frequency (including by tapping the
scope), plays the receive audio, and shows the band scope as a spectrum trace and a
scrolling waterfall. It is built as the base for full two-way rig control.

## Using it

- **Bands:** tap a band button. The app returns to the frequency and mode you last used
  on that band (remembered between launches), or a sensible default the first time.
- **Tuning, Icom style:** tap a digit of the frequency to make it the tuning step; a
  small ▼ marks it. Then use − / + (hold to repeat) or drag up/down on the frequency.
  Like the radio's dial, tuning snaps to the step (14.074 350 + 1 kHz -> 14.075 000).
  Tap the spectrum or waterfall to tune there, rounded to the step (at most 1 kHz).
  The red line marks where the radio is tuned.
- **Keyboard** (Mac, or iPad with a keyboard): ← / → move the ▼ step marker to a
  coarser / finer digit; ↑ / ↓ go to the next band up / down.
- **Frequency axis:** labels at round frequencies across the scope (e.g. every 50 kHz on
  a 300 kHz span), with matching faint grid lines on the spectrum.
- **Receiver:** the S-meter updates four times a second (green to S9, red above). The
  AF, RF and SQL sliders set audio gain, RF gain and squelch; FIL1–FIL3 choose the
  filter for the current mode. Turning the knobs on the radio updates the sliders.
- **Audio:** receive audio plays automatically; use the speaker button to mute and the
  slider for volume. It is 8 kHz 16-bit audio, which suits SSB/CW and weak Wi-Fi; set
  `rxSampleRate` in `IcomPacket.AudioOptions` to 16000 for better quality.

## Architecture

Four layers. Each uses only the layer directly below it, through one small interface.

```
 GUI/         SwiftUI views, RadioStore, ScopeModel          what you see
   │  RadioController  (methods, RigState, scope sweeps)
 Radio/       command queue, polling, RigState, RigProfile   what the radio is doing
   │  CIVCodec  (RadioCommand -> bytes, bytes -> RadioMessage)
 CIV/         CI-V frames and their meaning, no state        what the bytes mean
   │  RadioLink  (connect, send CI-V bytes, receive CI-V bytes)
 Transport/   Icom Wi-Fi protocol over UDP                   how the bytes travel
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

**Quick syntax check:** `python3 scripts/check-brackets.py` finds unbalanced brackets in
any Swift file without needing Xcode.

**Check the boundaries:** `sh scripts/check-layers.sh` reports any file that reaches
past the layer below it. The layers share one build target (so the code still drops
into Swift Playgrounds), so this script is what enforces the rules.

**Threading:** the transport runs on its own background queue. `RadioController`,
`CommandQueue`, `RadioStore` and `ScopeModel` are `@MainActor`; `RadioController`
moves incoming data onto the main thread in arrival order. Callbacks that cross
threads are `@Sendable`, so the code is valid under Swift 6 checking.

### Files

**Transport/**
| File | Contents |
|---|---|
| `RadioLink.swift` | The interface the layers above use (CI-V and audio channels) |
| `Icom/IcomNetworkLink.swift` | Login, token, stream request, CI-V stream |
| `Icom/IcomUDPStream.swift` | One UDP stream: handshake, pings, idles, re-sends |
| `Icom/IcomPacketLayout.swift` | Every packet size, type code and field offset |
| `Icom/IcomPacketBuilder.swift`, `Icom/IcomPacketParser.swift` | Pure functions to build and read packets |
| `Icom/IcomPasscode.swift` | Username/password encoding |
| `Bytes.swift` | Byte helpers, timer helper |

**CIV/**
| File | Contents |
|---|---|
| `CIVCodec.swift` | Encode commands, decode messages, match replies |
| `RadioCommand.swift` | Everything the app can ask the radio |
| `RadioMessage.swift` | Everything the app understands from the radio |
| `RadioTypes.swift` | `OperatingMode`, `ScopeMode`, `ScopeWavePart` |
| `CIVCode.swift` | Raw command codes; BCD helpers |
| `CIVFrame.swift` | Frame type and reassembly |

**Radio/**
| File | Contents |
|---|---|
| `RadioController.swift` | Connect, refresh, tune, set mode, scope on/off |
| `CommandQueue.swift` | One command at a time; waits for each reply |
| `RigState.swift` | What we know about the radio |
| `RigProfile.swift` | Facts about the IC-705 (address, modes, bands, scope size, timing) |
| `Band.swift` | Band list and per-band memory of frequency and mode |
| `SMeter.swift` | S-meter reading in S-units and dB over S9 |
| `AudioBlock.swift` | Received audio as passed to the GUI |
| `ScopeAssembler.swift` | Joins scope parts into sweeps |

**GUI/**
| File | Contents |
|---|---|
| `RadioStore.swift` | Owns the controller; publishes `RigState` |
| `PasswordStore.swift` | Keychain storage for the radio password |
| `ScopeModel.swift` | Spectrum, waterfall image, band edges |
| `ContentView.swift` | Screen layout |
| `FrequencyDisplay.swift` | Icom-style frequency readout: tap a digit for the step, drag to tune |
| `ConnectionBar.swift`, `TuningPanel.swift`, `BandBar.swift`, `ReceiverPanel.swift`, `ScopePanel.swift` | Panels (`ReceiverPanel` has the S-meter and level sliders; `ScopePanel` handles tap-to-tune) |
| `AudioPlayer.swift` | Plays received audio with a short jitter buffer |
| `SpectrumView.swift`, `WaterfallView.swift`, `WaterfallRenderer.swift` | Scope drawing |
| `FrequencyScale.swift`, `FrequencyTicks.swift` | Frequency axis labels and grid lines |

## Common changes

**Add a radio feature.** The S-meter is a complete worked example; follow it for
power, SWR or ALC (codes `15 11`, `15 12`, `15 13`):
1. `CIV/CIVCode.swift`: the code (`sMeter = [0x15, 0x02]`).
2. `CIV/RadioCommand.swift`: `case readSMeter`, with `.data(code: CIVCode.sMeter)` as its reply.
3. `CIV/RadioMessage.swift`: `case sMeter(raw: Int)`.
4. `CIV/CIVCodec.swift`: encoded in `body(for:)`, decoded in `decode(_:)`.
5. `Radio/RigState.swift`: `var sMeter: SMeter?`.
6. `Radio/RadioController.swift`: `handle(_:)` sets `state.sMeter`; `meterTask` polls it.
7. `GUI/ReceiverPanel.swift`: `SMeterView` shows `store.rig.sMeter`.

Until a reply is decoded it arrives in `RadioController.onOtherFrame`; print frames
there to see what the radio sends.

**Another Icom radio:** add a `RigProfile` (CI-V address, modes, scope size) and pass it
to `RadioStore(profile:)`.

**Change the look:** colours in `WaterfallPalette`, layout in `ContentView`, default
tuning step in `RigProfile.defaultTuningStep`.

**Packet logging:** set `logPackets = true` in `IcomNetworkLink.Settings` to print every
packet (except keepalives and audio) to the console when diagnosing a connection.

**Change network details:** `IcomNetworkLink.Settings` (ports, client name, audio
options); timing at the top of `IcomUDPStream`; polling and reply timeout in `RigProfile`.

## Radio setup (IC-705)

1. **MENU > SET > WLAN Set**: turn WLAN on and join your Wi-Fi network (Station),
   or use the radio's Access Point and join it from the iPad.
2. **WLAN Set > Remote Settings**: Network Control **ON**; set Network User1 ID and
   password; leave ports at **50001 / 50002 / 50003**.
3. **SET > Connectors > CI-V**: address at the default **A4h**.
4. Note the radio's IP address.
5. Close wfview, RS-BA1, SDR-Control and similar apps: only one network client can connect at a time.

**Login tips:** the user ID and password are at most 16 plain ASCII characters, and
leading/trailing spaces are ignored. If the radio refuses or ignores a login (it can do
this briefly after a session ended uncleanly, e.g. when the app is stopped from Xcode),
the app retries up to 3 times. With *Remember* on, the password is kept in the Keychain
for that radio address and user ID. The console shows the length of what was sent
(never the password itself), which reveals stray characters.

**Wi-Fi quality matters.** The IC-705's Wi-Fi is 2.4 GHz only and not very strong. The
app re-sends lost packets and re-sends the login, but a weak link still costs time. For
the most reliable connection keep the radio close to the access point, or use the
radio's own Access Point mode and join it directly from the iPad or Mac.

## Build and run

### Xcode (Mac): iPad, iPad simulator or native Mac app

1. Open `IC705Scope.xcodeproj` in Xcode 16 or later.
2. Target **IC705Scope** > Signing & Capabilities: choose your team (a free Apple ID
   is enough for your own devices; change the bundle ID if Xcode asks).
3. Pick a run destination:
   - **your iPad** (iPadOS 17+, connected by cable or on the same network), or
   - **My Mac** (macOS 14+): the same code runs as a native Mac app.
4. Allow **Local Network** access when asked, then enter the radio IP, Network User ID
   and password and tap **Connect**.

The Mac build runs sandboxed with incoming and outgoing network access enabled
(build settings `ENABLE_APP_SANDBOX`, `ENABLE_*_NETWORK_CONNECTIONS`).

### Swift Playgrounds (iPad or Mac), no Xcode needed

The sources build in both Swift 5 and Swift 6 language modes, so they drop into an
app playground unchanged.

1. In Swift Playgrounds, create a new **App**.
2. Delete the template's `ContentView.swift` and `MyApp.swift`.
3. Add every `.swift` file from the `App`, `Transport`, `CIV`, `Radio` and `GUI` folders
   (you can recreate the folders in the sidebar to keep the layers apart).
4. **App Settings > Capabilities > ＋**: add **Local Network**. On a Mac also add
   **Network Connections (macOS)**, outgoing and incoming.
5. Run, and allow local network access when asked.

`Info.plist` and the `.xcodeproj` are only for Xcode; Swift Playgrounds ignores them.

## Protocol notes

Packet layouts and the connection sequence were checked against the wfview source
(`include/packettypes.h`, `src/radio/icomudp*.cpp`, `src/radio/icomcommander.cpp`,
`rigs/IC-705.rig`). Icom does not document this protocol. Over the network the IC-705
sends each 475-point sweep as a single `27 00` message, amplitude 0–160.
