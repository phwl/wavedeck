# IC705Scope

## A Wi-Fi Control and Spectrum Display Application for the Icom IC-705

### User and Technical Manual

---

## Abstract

IC705Scope is an application for the Apple iPad and the Apple Mac that controls an Icom IC-705 transceiver over a wireless local area network. A band scope and waterfall are displayed, and the operating frequency, mode, filter, receiver levels, scope settings and transmitter can all be adjusted from the application. Received audio is reproduced on the host device, and microphone audio can be transmitted under a push-to-talk regime with several safeguards. In this manual the theory on which the application rests is set out, the two protocols through which the radio is reached are described, and the structure of the software and the procedures for installation and operation are explained. Particular attention is given to the network protocol, which is undocumented by the manufacturer and has been reconstructed from open-source implementations.

---

## 1. Introduction

The IC-705 is a portable all-mode transceiver covering the HF, 50 MHz, 144 MHz and 430 MHz amateur bands. Remote operation is supported by the radio through a wireless network interface, and a proprietary Icom client known as RS-BA1 is offered for that purpose on the Windows platform. No equivalent client is offered by the manufacturer for iPadOS or macOS. IC705Scope was written to fill that gap, initially as a waterfall display and subsequently as a two-way control surface.

Two protocols are involved. The radio is commanded by means of the Icom Communications Interface V, abbreviated CI-V, which is documented by Icom in a reference guide for the IC-705 [1]. Over the network, however, CI-V messages are carried inside a further protocol of UDP packets which handles authentication, session management, loss recovery and audio. That protocol is not published. Its structure is known from the wfview project [3] and from the kappanhang client [4], and the implementation in IC705Scope follows wfview closely.

The manual is organised as follows. Background theory concerning the radio, the spectrum display, signal strength measurement and packet audio is presented in Section 2. The CI-V protocol is described in Section 3 and the network protocol in Section 4. The architecture of the software is set out in Section 5. Installation is covered in Section 6 and operation in Section 7. Testing, troubleshooting and known limitations are discussed in Sections 8 to 10.

---

## 2. Background

### 2.1 The IC-705 transceiver

The receiver of the IC-705 is a software defined design. Below 25 MHz the radio frequency signal is converted directly to digital form by the analogue to digital converter, an arrangement described by Icom as RF direct sampling [2]. Above that frequency a down-conversion stage precedes the converter. Because the received spectrum exists inside the radio as a stream of digital samples, a real-time spectrum and waterfall can be computed within the radio itself, and the results are made available to external software through CI-V.

The radio is addressed on CI-V by a single byte. The default address of the IC-705 is A4 in hexadecimal, and a controlling computer conventionally uses E0 [1]. Both values are adopted by IC705Scope.

### 2.2 Spectrum and waterfall displays

A spectrum display presents the power of a signal as a function of frequency. In a digital receiver the display is normally obtained from the discrete Fourier transform of a block of samples, computed efficiently by a fast Fourier transform. Each output bin represents the energy in a narrow band of frequencies whose width is set by the sampling rate and the block length. Before the transform is taken, the block is usually multiplied by a window function so that leakage of strong signals into neighbouring bins is limited. The choice of window trades frequency resolution against the dynamic range over which weak signals can be distinguished from the skirts of strong ones, and the classical treatment of that compromise is due to Harris [5].

Power is displayed on a logarithmic scale because signals of interest commonly differ by many orders of magnitude. A difference of 10 dB corresponds to a power ratio of ten, and a difference of 20 dB to a ratio of one hundred. The reference level of a spectrum display fixes the power that is drawn at the top of the vertical axis. Raising the reference level brings strong signals back within the display, whereas lowering it reveals detail close to the noise floor.

In the IC-705 the transform, the windowing and the logarithmic scaling are all performed inside the radio. Each completed sweep is reduced to 475 points, and each point is reported as an amplitude between 0 and 160 [3]. These values are therefore already logarithmic and already scaled, and no further transform is performed by IC705Scope.

A waterfall is a time and frequency representation built from successive sweeps. Each new sweep is drawn as one row of coloured pixels, the colour of each pixel encoding the amplitude at that frequency, and earlier rows are moved downward. A continuous carrier thus appears as a vertical line, a keyed Morse signal as a dotted line, and a single sideband voice signal as an irregular band whose width matches the occupied bandwidth. Intermittent signals that would be missed on an instantaneous spectrum are retained on a waterfall for as long as their rows remain on screen.

The mapping from amplitude to colour largely determines how useful a waterfall is. In IC705Scope the mapping is governed by two parameters. The floor is a fraction of full scale below which every amplitude is drawn black, so that the noise floor can be suppressed. The range is the fraction of full scale over which the colour table is spread, and a smaller range therefore produces greater contrast. If an amplitude is denoted by *a*, the maximum amplitude by *A*, the floor by *f*, the range by *r* and the number of colours in the table by *N*, the colour index is computed as (*a* minus *fA*) multiplied by (*N* minus 1) and divided by *rA*, and the result is limited to the interval from 0 to *N* minus 1. Four colour tables are provided, namely Classic, Heat, Ocean and Grey.

### 2.3 Signal strength and the S-meter

Received signal strength is conventionally reported in S-units. The calibration in common use is that of IARU Region 1 Technical Recommendation R.1, agreed in 1981 [6]. Under that recommendation S9 on the HF bands corresponds to a receiver input of minus 73 dBm, which is 50 microvolts across 50 ohms, and each S-unit corresponds to 6 dB. Signals stronger than S9 are reported as decibels above S9, so that minus 63 dBm is reported as S9 plus 10 dB. On the VHF and UHF bands S9 is defined as minus 93 dBm [6][7].

The IC-705 reports its meter reading over CI-V as a number between 0 and 255 rather than in decibels. The relation between that number and S-units is not linear and is not stated in the reference guide. In IC705Scope the reading is converted by piecewise linear interpolation between calibration points taken from wfview [3]. A raw value of 0 is treated as S0, 120 as S9 and 241 as S9 plus 60 dB, with intermediate points at S1, S3, S5 and S7. The resulting labels should be regarded as indicative, since the accuracy of any S-meter is limited by the calibration of the receiver concerned.

### 2.4 Packet audio and jitter

Audio is carried from the radio as a sequence of UDP datagrams. UDP provides neither delivery guarantees nor ordering [8], and on a wireless network the interval between successive packets varies considerably even when none is lost. That variation is known as jitter. If each packet were played the moment it arrived, gaps would be heard whenever a packet was delayed.

The usual remedy is a jitter buffer, in which a short reserve of audio is accumulated before playback begins and is drawn down while late packets are awaited. The concept is described in connection with the Real-time Transport Protocol, where interarrival jitter is defined and its estimation is specified [9]. A longer buffer tolerates more jitter but adds latency. In IC705Scope playback is started once 0.15 s of audio has been accumulated. If more than 0.5 s is queued, as can occur after a network stall, newly arriving audio is discarded until the backlog has been reduced, so that the reproduced audio remains close to real time.

Received audio is requested from the radio as signed 16-bit linear PCM at a sampling rate of 8 kHz in a single channel. By the Nyquist criterion that rate represents audio up to 4 kHz, which is adequate for single sideband speech and for Morse. The data rate of 128 kbit/s is modest enough to be sustained over a weak wireless link. The sampling rate can be raised to 16 kHz in the source code if higher fidelity is wanted.

---

## 3. The CI-V protocol

### 3.1 Frame structure

CI-V is a byte-oriented command and response protocol. It was originally carried over a shared serial bus, and the same frames are carried unchanged over USB and over the network. Every frame begins with two preamble bytes of value FE and ends with a terminator byte of value FD [1]. The preamble is followed by the address of the receiving device and then by the address of the sending device. A command byte follows, and for many commands a subcommand byte and a data area come after it.

A frame sent from the controller to the radio therefore takes the form FE FE A4 E0 *Cn Sc data* FD, and the radio replies in the form FE FE E0 A4 *Cn Sc data* FD [1]. A command that sets a value and carries no reply data is acknowledged by the radio with a frame whose command byte is FB, meaning that the command was accepted, or FA, meaning that it was refused [1].

When the transceive function of the radio is enabled, changes made at the front panel are announced without being requested. Such announcements are addressed to 00, the broadcast address, and use command 00 for frequency and command 01 for mode. Turning the main dial on the radio is therefore reflected in the application without any polling delay.

Frames are reassembled from the incoming byte stream by searching for a preamble and then for the next terminator. Repeated preamble bytes are discarded, and an incomplete frame is retained until the remainder arrives. Accumulated data that contains no valid frame is discarded once it exceeds 4096 bytes.

### 3.2 Binary coded decimal encoding

Numerical values in CI-V are encoded in binary coded decimal. Each byte holds two decimal digits, one in each half of the byte, so that the decimal number 47 is sent as the byte 47 in hexadecimal. Frequencies are sent as five such bytes in order of increasing significance, the first byte holding the units and tens of hertz [1]. The frequency 14.074 MHz, which is 14 074 000 Hz, is accordingly sent as 00 40 07 14 00.

Levels such as AF gain, RF gain, squelch and RF power occupy the range 0 to 255 and are sent as two bytes holding four decimal digits with the most significant digit first [1]. A level of 128 is therefore sent as 01 28.

### 3.3 Commands used by the application

The commands used by IC705Scope are listed in Table 1. The command codes are taken from the CI-V reference guide [1] and were cross-checked against wfview [3].

*Table 1. CI-V commands used by IC705Scope.*

| Command | Subcommand | Purpose |
|---|---|---|
| 00 | none | Frequency change announced by the radio |
| 01 | none | Mode change announced by the radio |
| 03 | none | Read operating frequency |
| 0C | none | Read repeater offset (three BCD bytes) |
| 0D | none | Set repeater offset (three BCD bytes) |
| 0F | none | Duplex (10 simplex, 11 DUP minus, 12 DUP plus) |
| 04 | none | Read operating mode and filter |
| 05 | none | Set operating frequency (5 BCD bytes) |
| 06 | none | Set operating mode and filter |
| 11 | none | Attenuator (00 off, 20 for 20 dB) |
| 14 | 01 | AF gain (0 to 255) |
| 14 | 02 | RF gain (0 to 255) |
| 14 | 03 | Squelch level (0 to 255) |
| 14 | 0A | RF output power (0 to 255) |
| 15 | 02 | S-meter reading |
| 15 | 11 | Output power meter |
| 15 | 12 | SWR meter |
| 15 | 13 | ALC meter |
| 16 | 02 | Preamplifier (00 off, 01 P.AMP1, 02 P.AMP2) |
| 16 | 12 | AGC time constant (01 fast, 02 mid, 03 slow) |
| 16 | 22 | Noise blanker (00 off, 01 on) |
| 16 | 40 | Noise reduction (00 off, 01 on) |
| 16 | 42 | Repeater tone (00 off, 01 on) |
| 16 | 43 | Tone squelch (00 off, 01 on) |
| 1B | 00 | CTCSS tone frequency (tenths of a hertz in BCD) |
| 1A | 06 | DATA mode with filter (00 off, 01 on) |
| 1A | 05 01 18 | Transmit audio source in voice modes (DATA OFF MOD) |
| 1A | 05 01 19 | Transmit audio source in data modes (DATA MOD) |
| 1C | 00 | Transmit state (00 receive, 01 transmit) |
| 21 | 00 | RIT offset (two BCD bytes and a sign byte) |
| 21 | 01 | RIT on or off |
| 27 | 00 | Scope waveform data |
| 27 | 10 | Scope on or off |
| 27 | 11 | Scope data output over CI-V on or off |
| 27 | 14 | Scope mode (centre, fixed, scroll-centre, scroll-fixed) |
| 27 | 15 | Scope half-span in centre mode |
| 27 | 19 | Scope reference level |
| 27 | 1A | Scope sweep speed (fast, mid, slow) |

The operating modes understood by the application are LSB, USB, AM, CW, RTTY, FM, WFM, CW-R, RTTY-R and DV, carrying the CI-V codes 00 to 08 and 17 respectively. A mode code not in that list is displayed in hexadecimal rather than rejected.

### 3.4 Band scope data

Scope sweeps are delivered by the radio as frames with command 27 and subcommand 00. The first data byte selects the main or sub receiver, and the next two bytes give, in BCD, the number of the present part and the total number of parts in the sweep. The first part carries a header consisting of the scope mode, two frequencies of five BCD bytes each, and a flag that is set when the displayed range lies outside the band. In centre mode the two frequencies are the centre frequency and the half-span, so that the lower edge is the centre less the half-span and the upper edge is the centre plus the half-span. In the other modes they are the lower and upper edge frequencies directly. The header is followed by the amplitude values.

Over a USB connection a sweep is divided into eleven parts, the first carrying only the header [3]. Over the network the IC-705 has been observed to send each complete sweep of 475 points as a single part numbered 1 of 1. Both arrangements are handled by the application, which assembles parts into complete sweeps before they are displayed.

The scope span is set in centre mode as a half-span in hertz, encoded as one byte of 00 followed by five BCD bytes. Eight half-spans are offered, from 2.5 kHz to 500 kHz. The reference level is encoded as one byte of 00, followed by the absolute value of the level in tenths of a decibel as two BCD bytes, followed by a sign byte which is 01 for negative values. The permitted range is minus 20 dB to plus 20 dB in steps of 0.5 dB.

---

## 4. The RS-BA1 network protocol

### 4.1 Overview and provenance

When the IC-705 is controlled over a network, CI-V frames are not sent as bare datagrams. They are carried inside a session protocol developed by Icom for its RS-BA1 remote control software. No specification of that protocol has been published by Icom. Its structure has been determined by independent developers, and two open-source implementations are of particular relevance. The wfview project, written in C++, implements the protocol for a range of Icom transceivers [3]. The kappanhang client, written in Go, implements it for the IC-705 and opens a virtual serial port and audio channels on Linux [4]. The packet layouts, field offsets and connection sequence used in IC705Scope were checked against wfview version 2.22, principally the files include/packettypes.h, src/radio/icomudpbase.cpp, src/radio/icomudphandler.cpp, src/radio/icomudpcivdata.cpp and src/radio/icomudpaudio.cpp [3].

The description given here is therefore a description of observed behaviour. It is believed to be accurate for the firmware tested, but it carries no authority from the manufacturer and may change with future firmware.

Three UDP streams are used. Control traffic, comprising login, session tokens and stream negotiation, is exchanged on port 50001 of the radio. CI-V frames are exchanged on port 50002 and audio on port 50003 [3][4]. The ports used by the radio can be altered in its menus, and the actual CI-V and audio ports are in any case reported by the radio during negotiation, as described in Section 4.6.

### 4.2 The common header

Every packet begins with a header of sixteen bytes, laid out as shown in Table 2. Header fields are little-endian unless stated otherwise, and offsets throughout this section are given in hexadecimal. Packets of most kinds are recognised by their total length, and the length of each packet kind is fixed.

*Table 2. Common packet header.*

| Offset | Size | Field |
|---|---|---|
| 00 | 4 | Total packet length |
| 04 | 2 | Packet type |
| 06 | 2 | Sequence number |
| 08 | 4 | Identifier of the sending stream |
| 0C | 4 | Identifier of the receiving stream |

The packet types are 00 for data and idle packets, 01 for retransmission requests, 03 for the are-you-there probe, 04 for the I-am-here reply, 05 for disconnection, 06 for the are-you-ready and I-am-ready exchange, and 07 for pings [3].

Each stream is identified by a 32-bit number chosen by its originator. In IC705Scope the identifier is formed, as in wfview, from the local port number and the low bytes of the local IP address. The identifier of the radio is learned from its first reply and is placed in the receiving identifier field of every subsequent packet.

### 4.3 Establishment of a stream

Each of the three streams is established by the same exchange. An are-you-there packet of type 03 is sent by the client and repeated every 0.5 s until an I-am-here packet of type 04 is received, up to a limit of twenty attempts. An are-you-ready packet of type 06 is then sent, and the radio answers with a packet of the same type. Data may be exchanged on the stream from that point onward.

### 4.4 Keepalive and loss recovery

A stream is kept alive by pings. A ping packet is twenty-one bytes long and carries, after the common header, a byte that distinguishes a request from a reply and a 32-bit time stamp in milliseconds. Pings are sent by the client every 0.5 s and are answered by the radio, and pings received from the radio are answered in turn. When no other packet has been sent for 0.1 s, an idle packet of type 00 and length sixteen bytes is sent so that the sequence of tracked packets continues without interruption.

Sequence numbers begin at 1 and increase by one for each tracked packet. Gaps in the sequence received from the radio are detected, and the missing numbers are requested by means of packets of type 01. A request for a single packet is sent as a sixteen byte control packet whose sequence field holds the missing number. A request for several packets lists their sequence numbers in pairs, each number appearing twice. Requests are repeated every 0.1 s, up to four times for any one packet, after which the packet is abandoned. If more than fifty packets are missing at once, the record of missing packets is cleared and tracking is restarted, since recovery is then unlikely to succeed. Retransmitted packets are delivered to the layers above once only. A stream from which nothing has been received for 10 s is regarded as lost.

The radio applies the same mechanism to packets sent by the client. The most recent 500 tracked packets are therefore retained by the client so that any of them can be sent again on request.

### 4.5 Authentication

Once the control stream has been established, a login packet of 128 bytes is sent. After the common header it carries an inner header holding the payload length in big-endian form, a request and reply flag, a request type, an inner sequence number, a random 16-bit request identifier and a token field. The user name and password follow at offsets 40 and 50 in hexadecimal, each sixteen bytes long, and a client name, which is displayed on the radio, follows at offset 60. The inner sequence number is started at 30 in hexadecimal, as in wfview [3].

The user name and password are not sent in clear. Each character is replaced through a fixed substitution table of ninety-five entries, the index into the table being the character code plus its position in the string, less thirty-two, and wrapped where it would exceed the printable range [3]. The string "abc", for example, is sent as the bytes 38 2E 40. It should be understood that this transformation is an obfuscation and not encryption. The table is public, the transformation is reversible, and anyone able to capture packets on the wireless network could recover the credentials. The radio should therefore be operated only on a network that is trusted, and a password not used for any other purpose should be chosen.

The radio answers with a login reply of 96 bytes. The request identifier in the reply must match that of the login, and replies to earlier attempts are ignored. An error field holding FEFFFFFF in hexadecimal indicates that the credentials were refused. Otherwise a 32-bit token issued by the radio is found in the reply and is used in all later control packets.

Login replies are occasionally lost on a wireless link, and the radio may ignore a login for a short period after a previous session has ended without a proper disconnection. For these reasons the same login packet is sent again every 1.5 s while a reply is awaited. If no reply has arrived after 6 s, the attempt is abandoned and a fresh attempt is made 2 s later with a new request identifier, up to a total of three attempts. Credentials longer than sixteen characters, or containing characters outside printable ASCII, are reported to the operator before any attempt is made, and leading and trailing spaces are removed.

### 4.6 Token, capabilities, connection information and stream request

After a successful login a token packet of 64 bytes is sent to confirm the token. A field at offset 24, set to the big-endian value 0798 as in wfview, accompanies the request [3]. The token is renewed every 60 s for as long as the session lasts.

The radio then sends a capabilities packet. It consists of a header of 66 bytes followed by one record of 102 bytes for each radio served, and each record holds a GUID, a capability field, a MAC address, the radio name and its CI-V address. Where the capability field holds 8010 in hexadecimal, the radio is identified in later packets by its MAC address rather than by its GUID [3].

Connection information packets of 144 bytes are exchanged next. The radio uses them to report whether it is already in use by another client. When the radio is reported to be free, or after 2 s if no report arrives, the client sends a connection information packet of its own as a stream request. That packet carries the encoded user name, flags enabling receive and transmit audio, the codec and sampling rate for each direction, the local ports on which the client will listen for CI-V and audio, and a transmit buffer length in milliseconds. The local ports are chosen at random for each session, from 50100 to 54999 for CI-V and from 55000 to 59999 for audio, so that stale packets addressed to a previous session are not mistaken for current traffic.

The radio replies with a status packet of 80 bytes, in which the CI-V port and audio port of the radio are given in big-endian form at offsets 42 and 46 in hexadecimal. The client then establishes the CI-V and audio streams to those ports by the procedure of Section 4.3.

### 4.7 The CI-V stream

Before CI-V frames are exchanged, the CI-V stream is opened by a packet of twenty-two bytes carrying the code 01C0 and a magic byte of 04. That packet is repeated every 0.1 s until data is received. Each CI-V data packet then consists of a header of twenty-one bytes followed by the CI-V frame. The header holds the value C1 at offset 10, the length of the CI-V data as a little-endian number at offset 11, and a CI-V sequence number in big-endian form at offset 13 [3]. A closing packet with a magic byte of 00 is sent at disconnection.

It was found during development that the radio ends the session after a few seconds if the audio stream is not also established, even when no audio is wanted. The audio stream is therefore always opened.

### 4.8 The audio stream

Audio packets consist of a header of twenty-four bytes followed by samples. An identifier is held at offset 10, a big-endian sequence number at offset 12 and a big-endian length at offset 16 [3]. The identifier takes the value 0080, except that 9781 is used when the length of the audio data is A0 in hexadecimal, as in wfview. The codec values recognised are 01 for mu-law, 02 for unsigned 8-bit PCM and 04 for signed 16-bit little-endian PCM [3]. IC705Scope requests codec 04 in both directions. Transmitted audio is divided into blocks of 320 bytes, each of which holds 20 ms of audio at 8 kHz.

---

## 5. Software architecture

### 5.1 Layered structure

The software is divided into four layers, each of which depends only on the layer immediately below it. The arrangement is summarised in Table 3.

*Table 3. Layers of IC705Scope, from the screen downward.*

| Layer | Folder | Responsibility | Interface offered upward |
|---|---|---|---|
| Graphical interface | GUI | Views, keyboard map, audio playback, microphone | none |
| Radio control | Radio | Command queue, polling, radio state, safeguards | RadioController, RigState |
| CI-V codec | CIV | Meaning of CI-V frames, without state | CIVCodec, RadioCommand, RadioMessage |
| Transport | Transport | Icom network protocol over UDP | RadioLink |

The transport layer conveys CI-V bytes and audio samples between the radio and the host without interpreting them. The codec layer converts commands into bytes and bytes into messages. The radio control layer maintains a model of the state of the radio, schedules commands and enforces the transmit safeguards. The graphical layer presents that state and turns the actions of the operator into calls on the radio control layer.

The layers share a single build target, so that the source can be placed unchanged into a Swift Playgrounds project. Their boundaries are therefore enforced by a script, scripts/check-layers.sh, which reports any file that refers to any layer other than the one directly beneath it. The one deliberate exception is the file GUI/RadioStore.swift, in which the network link is created and handed to the radio controller. A link of another kind, such as Bluetooth or USB, could be substituted at that point without changes elsewhere, and a different Icom radio could be supported by the addition of a new radio profile.

### 5.2 Concurrency

Network input is received on a background dispatch queue. All radio state, the command queue and the user interface are confined to the main actor, and incoming data is transferred to the main thread in order of arrival. Callbacks that cross between threads are declared Sendable, and the source compiles without error under the strict concurrency checking of Swift 6 as well as under Swift 5.

### 5.3 The command queue

CI-V is a request and response protocol, and the radio responds poorly when commands arrive faster than they can be answered. Commands are therefore placed on a queue and sent one at a time. The next command is sent only when the reply to the present one has been received or when 0.5 s has elapsed without a reply. A read request is not queued twice. A newer set command replaces an older queued command of the same kind, so that rapid movement of a control results in the transmission of the latest value only.

The frequency, mode and receiver levels are read once a second. Scope settings are read every fifth poll. Meters are read four times a second, the S-meter during reception and the power, SWR and ALC meters during transmission. A level that has just been set by the operator is not overwritten by a poll for a short settling period, so that a slider does not jump back while the radio is still responding.

### 5.4 Updating the display

Two rules govern the interaction between interface controls and the radio, and both were adopted after defects were observed during development. First, the list of items in any picker whose selection reflects the state of the radio is held constant while the picker is displayed. On macOS a menu or segmented control records its selection by position, and a change in the number of items was found to cause the control to select a different value by itself and to send it to the radio. Second, actions arising from interface controls are passed to the radio controller on the next pass of the main run loop, never during the drawing of the screen, and a control that merely reports the value it was given sends nothing. Without those precautions the change in radio state produced by one command could provoke a redraw, the redraw could provoke a further command, and the application could become unresponsive.

---

## 6. Installation

### 6.1 Preparation of the radio

The wireless interface of the IC-705 is configured from the menu MENU, SET, WLAN Set. The radio may either be joined to an existing wireless network or be operated as an access point to which the iPad or Mac is joined directly. Under WLAN Set, Remote Settings, the Network Control function must be enabled and a Network User1 ID and password must be set [4]. The ports should be left at their defaults of 50001, 50002 and 50003. The CI-V address, found under SET, Connectors, CI-V, should be left at its default of A4. Under SET, Connectors, MOD Input, the settings DATA OFF MOD and DATA MOD select the source of transmit audio in voice and data modes respectively. Each may be set to MIC, USB, MIC and USB together, or WLAN [1], and audio sent from the application is used only when the relevant setting is WLAN [3][4]. These settings are read by the application after connection, and a warning is displayed in the transmit panel when either differs from WLAN. A button beside the warning sets both to WLAN through CI-V. The IP address of the radio should be noted.

Only one network client can be served by the radio at a time. Any other client, such as wfview, RS-BA1 or a similar application, must therefore be closed before IC705Scope is connected.

### 6.2 Building with Xcode

The project file IC705Scope.xcodeproj is opened in Xcode 16 or later. A development team is selected under Signing and Capabilities for the IC705Scope target, and the bundle identifier is changed if Xcode requests it. A free Apple account is sufficient for installation on devices owned by the developer. The application can be run on an iPad with iPadOS 17 or later, in the iPad simulator, or natively on a Mac with macOS 14 or later. The macOS build runs in the application sandbox, with outgoing and incoming network connections and audio input enabled through build settings.

### 6.3 Building with Swift Playgrounds

The source is also suitable for Swift Playgrounds on the iPad or the Mac. A new App project is created, the template files ContentView.swift and MyApp.swift are deleted, and every Swift file from the folders App, Transport, CIV, Radio and GUI is added. The capabilities Local Network and Microphone are added under App Settings, together with Network Connections when the playground is run on a Mac. The Info.plist file, the Xcode project, the tests and the scripts are needed only for Xcode and are ignored by Swift Playgrounds.

### 6.4 Permissions

Access to devices on the local network is subject to the local network privacy system of iPadOS and macOS [10]. The first attempt by the application to reach the radio causes a prompt to be displayed, and access must be allowed. If access has been refused, it can be restored under Settings, or System Settings on the Mac, in the Privacy and Security section, under Local Network [10]. A refusal typically shows itself as a report that the host is down or unreachable, even though the radio is operating normally. Microphone access is requested the first time that transmission is attempted.

---

## 7. Operation

### 7.1 Connection

The IP address of the radio, the network user ID and the password are entered in the connection bar at the top of the screen, and the Connect button is pressed. The progress of the login and of stream negotiation is reported in the status text beside the button. When the option Remember is selected, the password is stored in the system keychain against the address and user ID of the radio. When Auto-connect is also selected, a connection is attempted with the stored details each time the application is launched. The password itself is never written to the diagnostic log, although its length is recorded so that stray characters can be detected.

If a connection that has previously succeeded is lost, it is re-established automatically after delays of 2, 4, 8 and 16 s, and every 30 s thereafter. Automatic reconnection is not attempted after a refused login, so that the radio is not repeatedly presented with incorrect credentials. On the iPad the connection is released when the application is moved to the background, and it is restored when the application returns to the foreground.

### 7.2 Tuning

The operating frequency is shown in megahertz with a single decimal point and a space separating the hundreds of hertz, in the form 14.074 000. Tuning follows the convention of Icom radios. A digit of the frequency is tapped to make the place value of that digit the tuning step, and a small marker is displayed above the selected digit. The frequency is then changed by the minus and plus buttons, which repeat when held, by dragging vertically on the frequency display, or from the keyboard. As on the dial of the radio, the frequency is snapped to a multiple of the step, so that 14.074 350 increased by a step of 1 kHz becomes 14.075 000.

The frequency can also be set by tapping the spectrum or waterfall. The tapped position is converted to a frequency from the band edges of the current sweep and is rounded to the tuning step, or to 1 kHz if the step is coarser. A red line marks the frequency to which the radio is tuned.

### 7.3 Bands

A row of buttons gives access to the amateur bands covered by the IC-705. When a band is selected, the frequency and mode last used on that band are restored, or a default frequency and mode are used if the band has not previously been visited. The band memory is preserved between launches of the application.

### 7.4 Receiver controls

The S-meter is updated four times a second. The bar is drawn green up to S9 and red above, and the reading is given in S-units or in decibels above S9 as described in Section 2.3. The AF, RF and SQL sliders set the audio gain, the RF gain and the squelch level of the radio, and the filter selector chooses among the three filters FIL1, FIL2 and FIL3 for the current mode. Changes made with the knobs of the radio are reflected in the sliders at the next poll.

A row of small buttons beside the filter selector gives access to the remaining receiver functions, and each button is lit while its function is active. The P.AMP button steps through the settings OFF, P.AMP1 and P.AMP2, and a setting that the radio refuses on the current band is withdrawn at the next poll. The ATT button switches the 20 dB attenuator. The AGC button steps through the fast, mid and slow time constants, and its label shows the initial letter of the current setting. The NB and NR buttons switch the noise blanker and the noise reduction. These functions are read every two seconds, so changes made at the front panel of the radio are reflected within a few seconds.

Receive incremental tuning is controlled from the row that holds the frequency display. The RIT button switches the offset into use, the minus and plus buttons change it in steps of 10 Hz, and the CLR button returns it to zero. The offset is shown in kilohertz with three decimal places, in the manner of the display of the radio, and is limited to 9.999 kHz either side of the operating frequency. Beside the mode selector, the DATA button selects the data variant of the current mode, such as USB-D, in which the transmit audio is taken from the source named by DATA MOD. That variant is required by most digital mode software.

Repeater operation is supported in the FM and DV modes, in which a further button appears beside the DATA button. Its label summarises the duplex setting, the offset in megahertz and, where a tone is in use, the CTCSS frequency, in the form DUP minus 0.600 T 91.5. Pressing the button opens a small panel in which simplex, DUP minus or DUP plus is chosen, the offset is selected from presets between 0.1 MHz and 7.6 MHz, and the tone is enabled either for transmission alone (TONE) or for transmission and squelch together (TSQL). The tone frequency is chosen from the 48 CTCSS tones accepted by the IC-705. With DUP minus selected the transmit frequency lies below the receive frequency by the amount of the offset, and with DUP plus it lies above the receive frequency by the same amount. The settings are read again whenever the panel is opened, on entry to FM or DV, and every three seconds while either mode remains in use. The CI-V commands concerned are listed in Table 1, and the offset and tone codes follow wfview [3].

### 7.5 Scope and waterfall

The scope controls are divided into two groups. The first group is applied to the radio and comprises the scope mode, the span, the reference level and the sweep speed. Four modes are provided. In centre mode the display is centred on the operating frequency and moves with it. In fixed mode the edges of the display remain fixed while the operating frequency moves across it. The two scroll modes are variants of these in which the display is scrolled as the edges are reached. The span can be set only in the centre modes.

The second group affects only the display in the application and comprises the floor, the contrast and the colour table described in Section 2.2. These settings are preserved between launches. A frequency axis is drawn beneath the waterfall, with labels placed at round frequencies in steps of 1, 2 or 5 times a power of ten so that the labels are spaced at least 80 points apart. Faint grid lines are drawn at the same frequencies across the spectrum.

The display can be frozen with the Pause button, or with the P key, so that a signal can be examined at leisure. While the display is paused, new sweeps from the radio are discarded and a badge marked PAUSED is shown. The radio, the audio, the meters, the frequency display and tuning by tapping the waterfall continue to work normally. When the display is resumed, the waterfall is continued from the frozen image, and sweeps received during the pause are not shown.

### 7.6 Audio

Received audio is reproduced automatically once a connection has been made. A speaker button mutes the audio and a slider sets the volume. On the iPad an audio session is configured for simultaneous playback and recording so that transmission can begin without interruption of the received audio.

### 7.7 Transmission

Transmission is disabled when the application is first installed and must be enabled with the TX switch. Two modes of push-to-talk operation are offered. With the default setting the transmitter is keyed while the PTT button or the space bar is held. With the Latch option selected, one press keys the transmitter and a second press releases it. The PWR slider sets the RF output power, and the MIC slider sets the gain applied to the microphone signal. During transmission the output power, SWR and ALC meters are displayed, and an SWR of 2 or more is shown in red. The transmitting state is also made evident in three further ways. The digits of the frequency are drawn in red, a red badge marked TX is shown beside the name of the radio, and a red frame is drawn round the whole window. The state shown is that reported by the radio, so these indicators also appear when the radio is keyed from its own microphone.

If the radio reports that it is receiving shortly after the application has keyed it, the transmitter is released and a message is displayed. That condition arises when the PTT command is refused or when the time-out timer of the radio has expired.

Microphone audio is captured by the audio engine of the host, converted to a single channel at 8 kHz, encoded as 16-bit PCM and sent to the radio in blocks of 20 ms.

Several safeguards are applied, because a remote transmitter that remains keyed through a software or network fault could cause interference and could damage equipment. The transmitter is released automatically after 180 s. It is released whenever the application ceases to be the active application, since the release of a key cannot be detected reliably once focus has been lost. It is released when the connection fails and before any deliberate disconnection. The command that releases the transmitter is sent twice, so that the loss of a single packet does not leave the transmitter keyed. It remains the responsibility of the operator to confirm that remote operation is permitted under the terms of the relevant licence, and initial testing into a dummy load at low power is recommended.

### 7.8 The keyboard map

Every command of the interface can be assigned to a key, with or without modifier keys. The assignments are edited in a sheet opened from the keyboard button in the connection bar. A command is selected and the new key is then pressed. A key assigned to one command is removed from any other command to which it was previously assigned, and the default assignments can be restored at any time. Keys are not intercepted while a text field is being edited. The default assignments follow the conventions of the vi editor and are given in Table 4.

*Table 4. Default keyboard assignments.*

| Key | Command |
|---|---|
| L | Selected digit up |
| H | Selected digit down |
| K | Digit selector left, giving a coarser step |
| J | Digit selector right, giving a finer step |
| Up arrow | Next band up |
| Down arrow | Next band down |
| Right arrow | Wider span |
| Left arrow | Narrower span |
| M | Next mode |
| Shift M | Previous mode |
| F | Next filter |
| R | RIT on or off |
| Shift R | RIT offset cleared |
| Right bracket | RIT offset up by 10 Hz |
| Left bracket | RIT offset down by 10 Hz |
| G | Next AGC time constant |
| B | Noise blanker on or off |
| N | Noise reduction on or off |
| D | DATA mode on or off |
| U | Next duplex setting (simplex, DUP minus, DUP plus) |
| Full stop | Reference level up |
| Comma | Reference level down |
| C | Centre or fixed scope mode |
| P | Pause or resume the scope display |
| S | Mute or unmute audio |
| Shift up arrow | Volume up |
| Shift down arrow | Volume down |
| Space | Push to talk, held |
| Command K | Connect or disconnect |

The commands for tuning, RIT offset, reference level and volume are repeated while the key is held. The preamplifier, attenuator and repeater tone commands carry no default keys but can be assigned in the same way as any other command. The assignments are saved together with a list of the commands that existed at the time of saving. Commands added in later versions of the application therefore receive their default keys automatically, unless those keys have already been assigned elsewhere.

---

## 8. Testing and verification

A unit test target, IC705ScopeTests, is included and is run in Xcode with the Test command of the Product menu. No radio is needed. The tests examine the CI-V codec, including the encoding of frequencies, levels and scope settings and the decoding of replies. They examine the packet builders and parsers of the transport layer, using packets captured from a real IC-705 where possible, and they examine the encoding of passwords against known values. Further tests cover the snapping of frequencies to the tuning step, the conversion of meter readings, the choice of axis labels and the handling of key assignments.

Two scripts allow the source to be checked without Xcode. The script scripts/check-brackets.py reports unbalanced brackets in any Swift file, and the script scripts/check-layers.sh reports any violation of the layer boundaries described in Section 5.1.

For diagnosis of connection problems, every packet other than keepalives and audio can be written to the console by setting the property logPackets of IcomNetworkLink.Settings to true. CI-V frames that are not recognised by the codec are passed to the handler onOtherFrame of the radio controller, where they can be printed for study.

---

## 9. Troubleshooting

When the status text remains at the login stage, the most common causes are that Network Control is disabled on the radio, that another client is already connected, or that the user ID or password differs from that set in the radio. The radio may also ignore logins for a short time after a session has ended without a proper disconnection, as happens when the application is stopped from the debugger. The automatic retries described in Section 4.5 usually overcome that condition.

A report that the host is down or unreachable indicates either that the radio cannot be reached on the network or, on the Mac, that local network access has been refused to the application. The local network setting described in Section 6.4 should be checked first.

A connection that is made successfully but lost after a few seconds is characteristic of a weak wireless link. The radio should be placed closer to the access point, or the access point mode of the radio should be used and the host joined to it directly.

Messages in the Xcode console concerning the services linkd and AppIntents, a missing file named DetachedSignatures, or an unregistered factory are produced by the operating system and do not affect the application. Warnings that a picker selection is invalid may appear briefly at launch, before the radio has reported its settings, and are harmless. Repeated warnings that changes were published from within view updates indicate a defect of the kind described in Section 5.4 and should be reported together with a stack trace.

If the application stops responding, it can be paused from the debug bar in Xcode, and a stack trace of every thread can be printed by entering the command bt all at the debugger prompt. The trace shows whether the main thread is busy in the code of the application or is idle, in which case the fault lies elsewhere, most often in the network connection.

---

## 10. Limitations and further work

The network protocol has been reconstructed from open-source implementations rather than from a specification, and it may be altered by future firmware from Icom. The S-meter calibration is approximate, as discussed in Section 2.3. Audio is limited by default to a bandwidth of 4 kHz. The interface has been designed for the screen of an iPad or a Mac, and the iPhone is not supported. Control of the second VFO, split operation and the memory channels of the radio has not yet been implemented and is planned for a later version. The obfuscation of credentials described in Section 4.5 offers no protection against an observer on the same wireless network, and that weakness is inherent in the protocol rather than in the application.

---

## References

[1] Icom Inc., *IC-705 CI-V Reference Guide*, HF/VHF/UHF all mode transceiver. Osaka, Japan, Icom Inc. Available from www.icomjapan.com/support.

[2] Icom Inc., *IC-705 Instruction Manual (Basic Manual)*. Osaka, Japan, Icom Inc., 2021.

[3] E. H. Liggett, P. Taylor and contributors, *wfview*, version 2.22, open-source software licensed under the GNU General Public License version 3, 2017 to 2026. Source code available at gitlab.com/eliggett/wfview. Files consulted include include/packettypes.h, src/radio/icomudpbase.cpp, src/radio/icomudphandler.cpp, src/radio/icomudpcivdata.cpp, src/radio/icomudpaudio.cpp and rigs/IC-705.rig.

[4] N. Varga and A. Marton, *kappanhang*, open-source client for the Icom RS-BA1 protocol. Source code available at github.com/nonoo/kappanhang.

[5] F. J. Harris, "On the use of windows for harmonic analysis with the discrete Fourier transform," *Proceedings of the IEEE*, vol. 66, no. 1, pp. 51 to 83, 1978.

[6] International Amateur Radio Union Region 1, *IARU Region 1 Technical Recommendation R.1*, S-meter calibration. Brighton, United Kingdom, 1981.

[7] J. Verleijen (ed.), *VHF Managers Handbook*, version 9.01. International Amateur Radio Union Region 1, 2021, p. 115.

[8] J. Postel, *User Datagram Protocol*, RFC 768. Internet Engineering Task Force, 1980.

[9] H. Schulzrinne, S. Casner, R. Frederick and V. Jacobson, *RTP, A Transport Protocol for Real-Time Applications*, RFC 3550. Internet Engineering Task Force, 2003.

[10] Apple Inc., *TN3179, Understanding local network privacy*, Technical Note. Available at developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy.
