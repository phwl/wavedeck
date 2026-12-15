# WaveDeck

## A Wi-Fi Control and Spectrum Display Application for the Icom IC-705

### User and Technical Manual

Philip VK2APL, [philip.vk2apl@gmail.com](mailto:philip.vk2apl@gmail.com)

---

## Abstract

WaveDeck is an application for the Apple iPad and the Apple Mac that controls an Icom IC-705 transceiver over a wireless local area network. A band scope and waterfall are displayed, and the operating frequency, mode, filter, receiver levels, scope settings and transmitter can all be adjusted from the application. Received audio is reproduced on the host device, and microphone audio can be transmitted under a push-to-talk regime with several safeguards. Packets of the 1200-baud Amateur X.25 (AX.25) protocol can be decoded from the received audio and transmitted by a built-in software terminal node controller (TNC), Automatic Packet Reporting System (APRS) reports are listed and shown on a map, position beacons and messages can be sent, and the received audio can be recorded for later study. In this manual the theory on which the application rests is set out, the two protocols through which the radio is reached are described, and the structure of the software and the procedures for installation and operation are explained. Particular attention is given to the network protocol, which is undocumented by the manufacturer and has been reconstructed from open-source implementations.

---

## Abbreviations

The abbreviations used in this manual are listed below. Each is also expanded where it first appears in the text, except for the labels of controls and the names of meters, which are expanded only here.

| Abbreviation | Meaning |
|---|---|
| AF | Audio frequency |
| AGC | Automatic gain control |
| AI | Artificial intelligence |
| ALC | Automatic level control of the transmitter |
| AM | Amplitude modulation |
| AN | Automatic notch filter |
| APRS | Automatic Packet Reporting System |
| APRS-IS | APRS Internet Service |
| ASCII | American Standard Code for Information Interchange |
| ATT | Attenuator |
| AX.25 | Amateur X.25, the link-layer protocol of packet radio |
| BCD | Binary coded decimal |
| BSR | Band stacking register |
| CI-V | Icom Communications Interface V |
| CLR | Clear |
| COMP | Speech compressor |
| CSMA | Carrier sense multiple access |
| CSQL | Digital code squelch of D-STAR |
| CTCSS | Continuous tone coded squelch system |
| CW | Continuous wave (Morse telegraphy) |
| CW-R | CW received on the opposite sideband |
| D-STAR | Digital Smart Technologies for Amateur Radio |
| DD | Digital data, the high-speed data mode of D-STAR |
| DSP | Digital signal processing |
| DTCS | Digital tone coded squelch |
| DUP | Duplex (repeater offset) |
| DV | Digital voice (D-STAR) |
| FIL | Filter, as in FIL1 to FIL3 |
| FM | Frequency modulation |
| FTTH | Fibre to the home (a remote connection setting of the radio) |
| GNU | GNU's Not Unix, named in the GNU General Public License |
| GPS | Global Positioning System |
| GUI | Graphical user interface |
| GUID | Globally unique identifier |
| HDLC | High-Level Data Link Control |
| HF | High frequency, 3 to 30 MHz |
| IARU | International Amateur Radio Union |
| ID | Identifier |
| Id | Drain current of the transmitter, read as the supply current |
| IP | Internet Protocol |
| KISS | Keep it simple, stupid, the host protocol of TNCs |
| LAN | Local area network |
| LSB | Lower sideband |
| MAC | Media access control (hardware address) |
| MB | Megabyte |
| MEM | Memory channels |
| MIC | Microphone |
| MIT | Massachusetts Institute of Technology, named in the MIT License |
| MN | Manual notch filter |
| MONI | Monitor of the transmitted signal |
| MOD | Modulation input |
| NB | Noise blanker |
| NMEA | National Marine Electronics Association |
| NR | Noise reduction |
| NRZI | Non-return-to-zero inverted |
| P.AMP | Preamplifier |
| PBT | Passband tuning |
| PCM | Pulse code modulation |
| PSK | Phase-shift keying |
| PTT | Push to talk |
| PWR | Transmit power |
| RF | Radio frequency |
| RIT | Receiver incremental tuning |
| RTTY | Radioteletype |
| RTTY-R | RTTY received on the opposite sideband |
| SQL | Squelch |
| SSID | Secondary station identifier |
| SWR | Standing wave ratio |
| TCP | Transmission Control Protocol |
| TNC | Terminal node controller |
| TSQL | Tone squelch |
| TX | Transmit |
| UDP | User Datagram Protocol |
| UHF | Ultra high frequency, 300 MHz to 3 GHz |
| USB | Upper sideband, or Universal Serial Bus when a cable connection is meant |
| USB-D | USB in the data mode, and likewise LSB-D and FM-D |
| Vd | Supply voltage |
| VFO | Variable frequency oscillator |
| VHF | Very high frequency, 30 to 300 MHz |
| VOX | Voice-operated transmit switch |
| VPN | Virtual private network |
| WAV | Waveform Audio File Format |
| WFM | Wideband FM |
| WLAN | Wireless local area network |
| WPM | Words per minute, the speed of Morse code |

---

## 1. Introduction

The IC-705 is a portable all-mode transceiver covering the high frequency (HF), 50 MHz, 144 MHz and 430 MHz amateur bands. Remote operation is supported by the radio through a wireless network interface, and a proprietary Icom client known as RS-BA1 is offered for that purpose on the Windows platform. No equivalent client is offered by the manufacturer for iPadOS or macOS. WaveDeck was written to fill that gap, initially as a waterfall display and subsequently as a two-way control surface.

Two protocols are involved. The radio is commanded by means of the Icom Communications Interface V (CI-V), which is documented by Icom in a reference guide for the IC-705 [1]. Over the network, however, CI-V messages are carried inside a further protocol of User Datagram Protocol (UDP) packets which handles authentication, session management, loss recovery and audio. That protocol is not published. Its structure is known from two open-source clients, kappanhang [4] and wfview [3], and the implementation in WaveDeck draws on both. The relation between the application, the wireless link and the radio is illustrated in Figure 1.

At present only the IC-705 is supported. The application has been tested with that radio on an iPad running iPadOS and on a Mac running macOS, in both station and access point modes. A profile for the IC-9700 has also been written, as described in Appendix A, but it has not yet been tested with a radio. The same network protocol is, however, served by every Icom transceiver in which the RS-BA1 server is built, and such radios are expected to work once a profile describing each of them has been added, as discussed in Section 10. The IC-705 alone has a built-in wireless interface. The server is also found in the IC-7610, the IC-9700, the IC-7850 and the IC-7851, and in the IC-7800 and the IC-7700 from firmware versions 3.00 and 2.00 respectively [12]. It is offered too by the IC-7760 [13] and, with suitable firmware, by the IC-905 [14]. Those radios are joined to a network by Ethernet, and they can therefore be reached over Wi-Fi through any access point on the same network.

![Figure 1](figures/fig01-overview.png)

*Figure 1. The application and the IC-705 joined by three UDP streams over Wi-Fi, in station or access point mode.*

The manual is organised as follows. Background theory concerning the radio, the spectrum display, signal strength measurement and packet audio is presented in Section 2. The CI-V protocol is described in Section 3 and the network protocol in Section 4. The architecture of the software is set out in Section 5. Installation is covered in Section 6 and operation in Section 7. Testing, troubleshooting and known limitations are discussed in Sections 8 to 10, and the development of the software is described in Section 11.

The figures of this manual are also provided as editable PowerPoint drawings in doc/figures/figures.pptx, and a short presentation built from the same drawings is provided as doc/WaveDeck-overview.pptx. The script that draws them is kept in doc/figures/source.

---

## 2. Background

### 2.1 The IC-705 transceiver

The receiver of the IC-705 is a software defined design. Below 25 MHz the radio frequency (RF) signal is converted directly to digital form by the analogue to digital converter, an arrangement described by Icom as RF direct sampling [2]. Above that frequency a down-conversion stage precedes the converter. Because the received spectrum exists inside the radio as a stream of digital samples, a real-time spectrum and waterfall can be computed within the radio itself, and the results are made available to external software through CI-V.

The radio is addressed on CI-V by a single byte. The default address of the IC-705 is A4 in hexadecimal, and a controlling computer conventionally uses E0 [1]. Both values are adopted by WaveDeck.

### 2.2 Spectrum and waterfall displays

A spectrum display presents the power of a signal as a function of frequency. In a digital receiver the display is normally obtained from the discrete Fourier transform of a block of samples, computed efficiently by a fast Fourier transform. Each output bin represents the energy in a narrow band of frequencies whose width is set by the sampling rate and the block length. Before the transform is taken, the block is usually multiplied by a window function so that leakage of strong signals into neighbouring bins is limited. The choice of window trades frequency resolution against the dynamic range over which weak signals can be distinguished from the skirts of strong ones, and the classical treatment of that compromise is due to Harris [5].

Power is displayed on a logarithmic scale because signals of interest commonly differ by many orders of magnitude. A difference of 10 dB corresponds to a power ratio of ten, and a difference of 20 dB to a ratio of one hundred. The reference level of a spectrum display fixes the power that is drawn at the top of the vertical axis. Raising the reference level brings strong signals back within the display, whereas lowering it reveals detail close to the noise floor.

In the IC-705 the transform, the windowing and the logarithmic scaling are all performed inside the radio. Each completed sweep is reduced to 475 points, and each point is reported as an amplitude between 0 and 160 [3]. These values are therefore already logarithmic and already scaled, and no further transform is performed by WaveDeck.

A waterfall is a time and frequency representation built from successive sweeps. Each new sweep is drawn as one row of coloured pixels, the colour of each pixel encoding the amplitude at that frequency, and earlier rows are moved downward. A continuous carrier thus appears as a vertical line, a keyed Morse signal as a dotted line, and a single sideband voice signal as an irregular band whose width matches the occupied bandwidth. Intermittent signals that would be missed on an instantaneous spectrum are retained on a waterfall for as long as their rows remain on screen.

The mapping from amplitude to colour largely determines how useful a waterfall is. In WaveDeck the mapping is governed by two parameters. The floor is a fraction of full scale below which every amplitude is drawn black, so that the noise floor can be suppressed. The same floor sets the lower edge of the spectrum, whose height then spans the amplitudes from the floor to full scale, so that weak signals near the noise are enlarged in both displays by a single control. The range is the fraction of full scale over which the colour table is spread, and a smaller range therefore produces greater contrast. If an amplitude is denoted by *a*, the maximum amplitude by *A*, the floor by *f*, the range by *r* and the number of colours in the table by *N*, the colour index is computed as (*a* minus *fA*) multiplied by (*N* minus 1) and divided by *rA*, and the result is limited to the interval from 0 to *N* minus 1. Four colour tables are provided, namely Classic, Heat, Ocean and Grey.

### 2.3 Signal strength and the S-meter

Received signal strength is conventionally reported in S-units. The calibration in common use is that of International Amateur Radio Union (IARU) Region 1 Technical Recommendation R.1, agreed in 1981 [6]. Under that recommendation S9 on the HF bands corresponds to a receiver input of minus 73 dBm, which is 50 microvolts across 50 ohms, and each S-unit corresponds to 6 dB. Signals stronger than S9 are reported as decibels above S9, so that minus 63 dBm is reported as S9 plus 10 dB. On the very high frequency (VHF) and ultra high frequency (UHF) bands S9 is defined as minus 93 dBm [6][7].

The IC-705 reports its meter reading over CI-V as a number between 0 and 255 rather than in decibels. The relation between that number and S-units is not linear and is not stated in the reference guide. In WaveDeck the reading is converted by piecewise linear interpolation between calibration points taken from wfview [3]. A raw value of 0 is treated as S0, 120 as S9 and 241 as S9 plus 60 dB, with intermediate points at S1, S3, S5 and S7. The resulting labels should be regarded as indicative, since the accuracy of any S-meter is limited by the calibration of the receiver concerned.

### 2.4 Packet audio and jitter

Audio is carried from the radio as a sequence of UDP datagrams. UDP provides neither delivery guarantees nor ordering [8], and on a wireless network the interval between successive packets varies considerably even when none is lost. That variation is known as jitter. If each packet were played the moment it arrived, gaps would be heard whenever a packet was delayed.

The usual remedy is a jitter buffer, in which a short reserve of audio is accumulated before playback begins and is drawn down while late packets are awaited. The concept is described in connection with the Real-time Transport Protocol, where interarrival jitter is defined and its estimation is specified [9]. A longer buffer tolerates more jitter but adds latency. In WaveDeck playback is started once 0.15 s of audio has been accumulated. If more than 0.5 s is queued, as can occur after a network stall, newly arriving audio is discarded until the backlog has been reduced, so that the reproduced audio remains close to real time.

Received audio is requested from the radio as signed 16-bit linear pulse code modulation (PCM) in a single channel, at a sampling rate of 16 kHz by default. By the Nyquist criterion that rate represents audio up to 8 kHz, which exceeds the audio bandwidth of the receiver, and the margin improves both the sound and the decoding of packets. The data rate is 256 kbit/s. A rate of 8 kHz may be chosen instead with the option High-quality audio in the connection panel. That rate represents audio up to 4 kHz, which is adequate for single sideband speech and for Morse, and its data rate of 128 kbit/s is more easily sustained over a weak wireless link. The choice takes effect at the next connection. Transmitted audio is always sent at 8 kHz, since the transmitter passes only frequencies below about 3 kHz and nothing would be gained at a higher rate.

---

### 2.5 Packet radio, AX.25 and APRS

Packet radio carries digital frames over ordinary voice transceivers. On the VHF bands the usual method transmits 1200 bits per second by audio frequency-shift keying, in which a tone of 1200 Hz, called mark, and a tone of 2200 Hz, called space, are applied to the microphone input of a frequency modulation (FM) transmitter, following the Bell 202 modem standard. The data are coded by non-return-to-zero inverted (NRZI) coding, so that a change of tone represents a binary zero and the absence of a change represents a one. Since the tones pass through the pre-emphasis of the transmitter and the de-emphasis of the receiver, they seldom arrive at equal amplitude, and a demodulator must tolerate a difference of several decibels between them, a difference that is known as twist.

The frames follow the AX.25 link-layer protocol, which is derived from High-Level Data Link Control (HDLC) [15]. Each frame is delimited by the flag 01111110, a zero is inserted after any five consecutive ones within the frame so that the flag cannot occur there, and the frame is closed by a 16-bit frame check sequence computed with the polynomial x^16 + x^12 + x^5 + 1. Bytes are sent with the least significant bit first. The address field holds the call signs of the destination, the source and up to eight digipeaters in seven bytes each, and the information field follows a control byte and a protocol identifier.

The Automatic Packet Reporting System, APRS, uses unnumbered AX.25 frames to broadcast positions, objects, messages and status reports [16]. The kind of report is identified by the first byte of the information field. A position may be written as text in degrees and decimal minutes, compressed into characters of base 91, or encoded by the Mic-E method, in which the latitude is carried in the destination call sign and the longitude, speed and course in the information field. In Australia APRS is operated on 145.175 MHz.

## 3. The CI-V protocol

### 3.1 Frame structure

CI-V is a byte-oriented command and response protocol. It was originally carried over a shared serial bus, and the same frames are carried unchanged over the Universal Serial Bus (USB) and over the network. Every frame begins with two preamble bytes of value FE and ends with a terminator byte of value FD [1]. The preamble is followed by the address of the receiving device and then by the address of the sending device. A command byte follows, and for many commands a subcommand byte and a data area come after it.

A frame sent from the controller to the radio therefore takes the form FE FE A4 E0 *Cn Sc data* FD, and the radio replies in the form FE FE E0 A4 *Cn Sc data* FD [1]. A command that sets a value and carries no reply data is acknowledged by the radio with a frame whose command byte is FB, meaning that the command was accepted, or FA, meaning that it was refused [1].

When the transceive function of the radio is enabled, changes made at the front panel are announced without being requested. Such announcements are addressed to 00, the broadcast address, and use command 00 for frequency and command 01 for mode. Turning the main dial on the radio is therefore reflected in the application without any polling delay.

Frames are reassembled from the incoming byte stream by searching for a preamble and then for the next terminator. Repeated preamble bytes are discarded, and an incomplete frame is retained until the remainder arrives. Accumulated data that contains no valid frame is discarded once it exceeds 4096 bytes.

### 3.2 Binary coded decimal encoding

Numerical values in CI-V are encoded in binary coded decimal (BCD). Each byte holds two decimal digits, one in each half of the byte, so that the decimal number 47 is sent as the byte 47 in hexadecimal. Frequencies are sent as five such bytes in order of increasing significance, the first byte holding the units and tens of hertz [1]. The frequency 14.074 MHz, which is 14 074 000 Hz, is accordingly sent as 00 40 07 14 00. The layout of a frame and the encoding of a frequency are illustrated in Figure 2.

![Figure 2](figures/fig06-civ.png)

*Figure 2. Structure of a CI-V frame, with the frame that sets the frequency 14.074 000 MHz.*

Levels such as audio frequency (AF) gain, RF gain, squelch and RF power occupy the range 0 to 255 and are sent as two bytes holding four decimal digits with the most significant digit first [1]. A level of 128 is therefore sent as 01 28.

### 3.3 Commands used by the application

The commands used by WaveDeck are listed in Table 1. The command codes are taken from the CI-V reference guide [1] and were cross-checked against wfview [3].

*Table 1. CI-V commands used by WaveDeck.*

| Command | Subcommand | Purpose |
|---|---|---|
| 00 | none | Frequency change announced by the radio |
| 01 | none | Mode change announced by the radio |
| 03 | none | Read operating frequency |
| 0C | none | Read repeater offset (three BCD bytes) |
| 0D | none | Set repeater offset (three BCD bytes) |
| 0F | none | Split (00 off, 01 on) and duplex (10 simplex, 11 DUP minus, 12 DUP plus) |
| 04 | none | Read operating mode and filter |
| 05 | none | Set operating frequency (5 BCD bytes) |
| 06 | none | Set operating mode and filter |
| 07 | none | VFO mode, leaving memory mode |
| 07 | 00, 01 | Select VFO A or VFO B |
| 07 | A0 | Copy the selected VFO to the other (A=B) |
| 07 | B0 | Exchange the two VFOs |
| 08 | none | Select a memory channel (two BCD bytes), entering memory mode |
| 08 | A0 | Select a memory group (two BCD bytes) |
| 09 | none | Write the VFO to the selected memory channel |
| 11 | none | Attenuator (00 off, 20 for 20 dB) |
| 14 | 01 | AF gain (0 to 255) |
| 14 | 02 | RF gain (0 to 255) |
| 14 | 03 | Squelch level (0 to 255) |
| 14 | 06 | Noise reduction level |
| 14 | 07, 08 | Twin PBT inner and outer (128 at the centre) |
| 14 | 09 | CW pitch (0 for 300 Hz, 128 for 600 Hz, 255 for 900 Hz) |
| 14 | 0A | RF output power (0 to 255) |
| 14 | 0C | CW keying speed (0 for 6 WPM to 255 for 48 WPM) |
| 14 | 0D | Manual notch position (128 at the centre) |
| 14 | 0E | Speech compressor level (0 to 255 for COMP 0 to 10) |
| 14 | 12 | Noise blanker level |
| 14 | 15 | Monitor level |
| 14 | 16 | VOX gain |
| 15 | 02 | S-meter reading |
| 15 | 11 | Output power meter |
| 15 | 12 | SWR meter |
| 15 | 13 | ALC meter |
| 15 | 15 | Supply voltage, Vd (75 for 5 V, 241 for 16 V) |
| 15 | 16 | Supply current, Id (121 for 2 A, 241 for 4 A) |
| 16 | 02 | Preamplifier (00 off, 01 P.AMP1, 02 P.AMP2) |
| 16 | 12 | AGC time constant (01 fast, 02 mid, 03 slow) |
| 16 | 22 | Noise blanker (00 off, 01 on) |
| 16 | 40 | Noise reduction (00 off, 01 on) |
| 16 | 41 | Automatic notch (00 off, 01 on) |
| 16 | 42 | Repeater tone (00 off, 01 on) |
| 16 | 43 | Tone squelch (00 off, 01 on) |
| 16 | 44 | Speech compressor (00 off, 01 on) |
| 16 | 45 | Monitor (00 off, 01 on) |
| 16 | 46 | VOX (00 off, 01 on) |
| 16 | 47 | CW break-in (00 off, 01 semi, 02 full) |
| 16 | 48 | Manual notch (00 off, 01 on) |
| 16 | 57 | Manual notch width (00 wide, 01 mid, 02 narrow) |
| 17 | none | Send CW text (up to 30 characters; FF stops sending) |
| 1B | 00 | CTCSS tone frequency (tenths of a hertz in BCD) |
| 1A | 00 | Contents of a memory channel |
| 1A | 01 | Contents of a band stacking register |
| 1A | 06 | DATA mode with filter (00 off, 01 on) |
| 1A | 05 01 18 | Transmit audio source in voice modes (DATA OFF MOD) |
| 1A | 05 01 19 | Transmit audio source in data modes (DATA MOD) |
| 1C | 00 | Transmit state (00 receive, 01 transmit) |
| 21 | 00 | RIT offset (two BCD bytes and a sign byte) |
| 21 | 01 | RIT on or off |
| 23 | 00 | Position from the GPS receiver of the radio |
| 25 | 01 | Frequency of the unselected VFO (the transmit frequency in split) |
| 27 | 00 | Scope waveform data |
| 27 | 10 | Scope on or off |
| 27 | 11 | Scope data output over CI-V on or off |
| 27 | 14 | Scope mode (centre, fixed, scroll-centre, scroll-fixed) |
| 27 | 15 | Scope half-span in centre mode |
| 27 | 19 | Scope reference level |
| 27 | 1A | Scope sweep speed (fast, mid, slow) |

The operating modes understood by the application are lower sideband (LSB), upper sideband (USB), amplitude modulation (AM), continuous wave (CW), radioteletype (RTTY), FM, wideband FM (WFM), reversed CW (CW-R), reversed RTTY (RTTY-R) and digital voice (DV), carrying the CI-V codes 00 to 08 and 17 respectively. A mode code not in that list is displayed in hexadecimal rather than rejected.

### 3.4 Band scope data

Scope sweeps are delivered by the radio as frames with command 27 and subcommand 00. The first data byte selects the main or sub receiver, and the next two bytes give, in BCD, the number of the present part and the total number of parts in the sweep. The first part carries a header consisting of the scope mode, two frequencies of five BCD bytes each, and a flag that is set when the displayed range lies outside the band. In centre mode the two frequencies are the centre frequency and the half-span, so that the lower edge is the centre less the half-span and the upper edge is the centre plus the half-span. In the other modes they are the lower and upper edge frequencies directly. The header is followed by the amplitude values.

Over a USB connection a sweep is divided into eleven parts, the first carrying only the header [3]. Over the network the IC-705 has been observed to send each complete sweep of 475 points as a single part numbered 1 of 1. Both arrangements are handled by the application, which assembles parts into complete sweeps before they are displayed. The frames arrive on the CI-V stream and pass up through the layers of the software described in Section 5. They are received by IcomNetworkLink in the transport layer, decoded by CIVCodec in the codec layer, assembled into sweeps by ScopeAssembler in the radio control layer, and drawn by WaterfallRenderer in the graphical layer. The path of the data from the radio to the display, and the scope commands of group 27 listed in Table 1, are illustrated in Figure 3.

![Figure 3](figures/fig07-scope.png)

*Figure 3. Path of scope data through the layers of WaveDeck to the waterfall, with the mapping from amplitude to colour and the scope commands of group 27.*

The scope span is set in centre mode as a half-span in hertz, encoded as one byte of 00 followed by five BCD bytes. Eight half-spans are offered, from 2.5 kHz to 500 kHz. The reference level is encoded as one byte of 00, followed by the absolute value of the level in tenths of a decibel as two BCD bytes, followed by a sign byte which is 01 for negative values. The permitted range is minus 20 dB to plus 20 dB in steps of 0.5 dB.

---

### 3.5 Overview of the command set

The commands used by the application form only part of the command set of the IC-705, which is summarised in Table 2. The groups are distinguished by the first byte of the command, and within most groups a second byte selects a particular item. Together the CI-V reference guide [1] and the IC-705 definition file of wfview [3] describe about 140 commands. The simplest read or set a single value, such as the frequency through 03 and 05. The larger groups behave as tables, so that 14 holds nineteen continuously variable levels, 15 holds ten meters, 16 holds nineteen switched functions, and 27 holds sixteen scope settings together with the waveform data. The group 1A is the most varied. It gives access to memory contents, band stacking registers and filter widths, and its subcommand 05 reaches almost every item of the set mode menu by number, which is the means by which the modulation (MOD) input is set to wireless local area network (WLAN). Commands 00 and 01 are sent by the radio without a request whenever the frequency or mode changes, and FB and FA confirm or refuse a setting. Commands for D-STAR, the digital voice system of the Japan Amateur Radio League, are not included in the table. Of the Global Positioning System (GPS) commands of group 23, only the reading of the position of the radio is used.

*Table 2. Groups of CI-V commands of the IC-705, with those used by WaveDeck marked.*

| Command bytes | Group | Contents | Used |
|---|---|---|---|
| 00 01 03 04 05 06 | Frequency and mode | Reading, setting and reporting of the operating frequency and mode | Yes |
| 25 26 | Other VFO | Frequency and mode of either VFO without switching | Yes |
| 07 08 | VFO and memory selection | VFO A or B, equalisation and exchange of the VFOs, memory mode and group | Yes |
| 09 0A 0B | Memory channels | Writing, transfer to the VFO and clearing, with contents read through 1A 00 | Yes |
| 0D 0F | Duplex and split | Repeater offset, simplex, DUP minus, DUP plus and split | Yes |
| 0E 10 | Scan and tuning step | Starting and stopping of scans and the dial step | No |
| 11 21 | Attenuator and RIT | The 20 dB attenuator, the RIT offset and the RIT switch | Yes |
| 14 | Levels | AF, RF, squelch, RF power, microphone gain, NR, PBT, CW pitch and others, nineteen in all | Yes |
| 15 | Meters | S-meter, squelch state, power, SWR, ALC, compression, supply voltage and drain current | Yes |
| 16 | Function switches | Preamplifier, AGC, NB, NR, notch filters, tone, TSQL, VOX and others, nineteen in all | Yes |
| 1A | Settings | Band stacking registers, filter width, set mode items through 1A 05 and DATA mode through 1A 06 | Yes |
| 1B | Tones and codes | Tone and TSQL frequencies and the DTCS and CSQL codes | Yes |
| 1C 17 28 | Transmission | PTT, antenna tuner, transmit frequency, and CW and voice messages | Yes |
| 23 | GPS | Position, course, speed and time from the GPS receiver, and the GPS settings | Yes |
| 27 | Scope | Waveform data, mode, span, edges, reference level and speed, sixteen settings in all | Yes |
| 19 18 13 | Radio | Transceiver identification, read at login, power switching and speech announcement | Yes |
| FB FA | Replies | Acceptance or refusal of a setting | Yes |

## 4. The RS-BA1 network protocol

### 4.1 Overview and provenance

When the IC-705 is controlled over a network, CI-V frames are not sent as bare datagrams. They are carried inside a protocol developed by Icom for its RS-BA1 remote control software, which is referred to in this manual as the RS-BA1 protocol. No specification of that protocol has been published by Icom. Its structure has been determined by independent developers, and two open-source implementations are of particular relevance, both of which were consulted for WaveDeck. The kappanhang client, written in Go, implements the protocol for the IC-705 and related radios and opens a virtual serial port and audio channels on Linux [4]. The wfview project, written in C++, implements it for a range of Icom transceivers [3]. The packet layouts, field offsets and connection sequence used in WaveDeck were checked against the source of wfview, and the encoding of the password, together with the advice on the settings of the radio and of the wireless network, is taken from kappanhang.

The purpose of kappanhang differs from that of WaveDeck. No display is provided by it, and it acts instead as a bridge between the radio and other software. A virtual sound card is created through PulseAudio, a built-in rigctld server allows the radio to be controlled by Hamlib clients such as WSJT-X, and the CI-V stream is offered both as a virtual serial port and on Transmission Control Protocol (TCP) port 4531 [4]. Besides the IC-705, the IC-9700, the IC-7610 and the IC-785x are reported as compatible, as is the RS-BA1 server software run on a computer [4]. WaveDeck, by contrast, is a self-contained application in which the spectrum display, the controls and the audio are combined, and no further software is required on the iPad or the Mac.

The description given here is therefore a description of observed behaviour. It is believed to be accurate for the firmware tested, but it carries no authority from the manufacturer and may change with future firmware.

Three UDP streams are used. The control stream, which carries the login, the session tokens and the negotiation of the other streams, is exchanged with port 50001 of the radio. The CI-V stream carries CI-V frames on port 50002, and the audio stream carries audio on port 50003 [3][4]. The ports used by the radio can be altered in its menus, and the actual CI-V and audio ports are in any case reported by the radio during negotiation, as described in Section 4.6. The resulting stack of protocols is illustrated in Figure 4.

![Figure 4](figures/fig02-stack.png)

*Figure 4. The protocol stack, coloured by the part of WaveDeck, or of the operating system, that handles each layer.*

Each layer of the stack is handled by one part of the software. The CI-V frames are built and read by the codec layer, in CIVCodec. The login, the stream set-up and the RS-BA1 header, with its sequence numbers, pings and retransmission requests, are handled by the transport layer, in IcomNetworkLink, which runs one IcomUDPStream for each of the three streams. The audio samples are passed through the transport layer to the graphical layer, where they are played and recorded by AudioPlayer and MicrophoneCapture. UDP, IP and Wi-Fi are the standard internet protocols. They are implemented by the operating system rather than by WaveDeck, which reaches them through NWConnection in the Network framework of Apple. The same colours are used for these parts in the later figures.

### 4.2 The common header

Every packet of the RS-BA1 protocol is sent as one UDP datagram and begins with a header of sixteen bytes, laid out as shown in Table 3. Header fields are little-endian unless stated otherwise, and offsets throughout this section are given in hexadecimal. Packets of most kinds are recognised by their total length, and the length of each packet kind is fixed.

*Table 3. Common packet header.*

| Offset | Size | Field |
|---|---|---|
| 00 | 4 | Total packet length |
| 04 | 2 | Packet type |
| 06 | 2 | Sequence number |
| 08 | 4 | Identifier of the sending stream |
| 0C | 4 | Identifier of the receiving stream |

The packet types are 00 for data and idle packets, 01 for retransmission requests, 03 for the are-you-there probe, 04 for the I-am-here reply, 05 for disconnection, 06 for the are-you-ready and I-am-ready exchange, and 07 for pings [3]. The header is followed by a payload whose kind depends on the stream. On the control stream it is the login, a token or the stream set-up, on the CI-V stream it is a CI-V frame, and on the audio stream it is a block of PCM samples. Packets that carry no payload, such as the probes and single retransmission requests, consist of the header alone. The header, the payloads and the packet types are illustrated together in Figure 5, in the colours of Figure 4.

![Figure 5](figures/fig04-header.png)

*Figure 5. The RS-BA1 header and the three kinds of payload within a UDP datagram, with the values of the type field.*

Each stream is identified by a 32-bit number chosen by its originator. In WaveDeck the identifier is formed, as in wfview, from the local port number and the low bytes of the local Internet Protocol (IP) address. The identifier of the radio is learned from its first reply and is placed in the receiving identifier field of every subsequent packet.

### 4.3 Establishment of a stream

Each of the three streams is established by the same exchange. An are-you-there packet of type 03 is sent by the client and repeated every 0.5 s until an I-am-here packet of type 04 is received, up to a limit of twenty attempts. An are-you-ready packet of type 06 is then sent, and the radio answers with a packet of the same type. Data may be exchanged on the stream from that point onward.

### 4.4 Keepalive and loss recovery

A stream is kept alive by pings. A ping packet is twenty-one bytes long and carries, after the common header, a byte that distinguishes a request from a reply and a 32-bit time stamp in milliseconds. Pings are sent by the client every 0.5 s and are answered by the radio, and pings received from the radio are answered in turn. When no other packet has been sent for 0.1 s, an idle packet of type 00 and length sixteen bytes is sent so that the sequence of tracked packets continues without interruption.

Sequence numbers begin at 1 and increase by one for each tracked packet. Gaps in the sequence received from the radio are detected, and the missing numbers are requested by means of packets of type 01. A request for a single packet is sent as a sixteen byte control packet whose sequence field holds the missing number. A request for several packets lists their sequence numbers in pairs, each number appearing twice. Requests are repeated every 0.1 s, up to four times for any one packet, after which the packet is abandoned. If more than fifty packets are missing at once, the record of missing packets is cleared and tracking is restarted, since recovery is then unlikely to succeed. Retransmitted packets are delivered to the layers above once only. A stream from which nothing has been received for 10 s is regarded as lost.

The radio applies the same mechanism to packets sent by the client. The most recent 500 tracked packets are therefore retained by the client so that any of them can be sent again on request. Both mechanisms are illustrated in Figure 6.

Somewhat different timing is used by kappanhang. Pings are sent by it every 3 s, a session is abandoned when no reply to a ping has been received within 3 s, received audio is held in a buffer of 100 ms, and an audio stream that has been silent for 5 s is treated as failed [4]. The radio itself is reported by the same source to send pings every 100 ms. The values used by WaveDeck follow wfview [3], and both sets of values are evidently accepted by the radio.

A distinction is drawn in kappanhang between retransmission requests and lost packets, and that distinction is useful when the quality of a link is judged [4]. Retransmission requests show that packets were delayed or dropped by the wireless link but were then recovered, so that no effect is heard. Lost packets are those for which every request failed, and they are heard as gaps in the audio or seen as missing replies to CI-V commands. A steady count of retransmission requests is therefore no cause for concern, provided that losses remain at zero. The number of retransmissions requested by the radio is counted by each stream of WaveDeck for that purpose.

![Figure 6](figures/fig05-keepalive.png)

*Figure 6. Recovery of a lost packet, and the timing rules that keep a stream alive.*

### 4.5 Authentication

Once the control stream has been established, a login packet of 128 bytes is sent. After the common header it carries an inner header holding the payload length in big-endian form, a request and reply flag, a request type, an inner sequence number, a random 16-bit request identifier and a token field. The user name and password follow at offsets 40 and 50 in hexadecimal, each sixteen bytes long, and a client name, which is displayed on the radio and is set to WaveDeck, follows at offset 60. The inner sequence number is started at 30 in hexadecimal, as in wfview [3].

The user name and password are not sent in clear. Each character is replaced through a fixed substitution table of ninety-five entries, the index into the table being the character code plus its position in the string, less thirty-two, and wrapped where it would exceed the printable range. The table used by WaveDeck is taken from kappanhang under the MIT License [4], where the algorithm is credited to W6EL, and the same table appears in wfview [3]. The string "abc", for example, is sent as the bytes 38 2E 40. It should be understood that this transformation is an obfuscation and not encryption. The table is public, the transformation is reversible, and anyone able to capture packets on the wireless network could recover the credentials. The radio should therefore be operated only on a network that is trusted, and a password not used for any other purpose should be chosen.

The radio answers with a login reply of 96 bytes. The request identifier in the reply must match that of the login, and replies to earlier attempts are ignored. An error field holding FEFFFFFF in hexadecimal indicates that the credentials were refused. Otherwise a 32-bit token issued by the radio is found in the reply and is used in all later control packets.

Login replies are occasionally lost on a wireless link, and the radio may ignore a login for a short period after a previous session has ended without a proper disconnection. For these reasons the same login packet is sent again every 1.5 s while a reply is awaited. If no reply has arrived after 6 s, the attempt is abandoned and a fresh attempt is made 2 s later with a new request identifier, up to a total of three attempts. Credentials longer than sixteen characters, or containing characters outside the printable range of the American Standard Code for Information Interchange (ASCII), are reported to the operator before any attempt is made, and leading and trailing spaces are removed.

### 4.6 Token, capabilities, connection information and stream request

After a successful login a token packet of 64 bytes is sent to confirm the token. A field at offset 24, set to the big-endian value 0798 as in wfview, accompanies the request [3]. The token is renewed every 60 s for as long as the session lasts.

The radio then sends a capabilities packet. It consists of a header of 66 bytes followed by one record of 102 bytes for each radio served, and each record holds a globally unique identifier (GUID), a capability field, a media access control (MAC) address, the radio name and its CI-V address. Where the capability field holds 8010 in hexadecimal, the radio is identified in later packets by its MAC address rather than by its GUID [3].

Connection information packets of 144 bytes are exchanged next. The radio uses them to report whether it is already in use by another client. When the radio is reported to be free, or after 2 s if no report arrives, the client sends a connection information packet of its own as a stream request. That packet carries the encoded user name, flags enabling receive and transmit audio, the codec and sampling rate for each direction, the local ports on which the client will listen for CI-V and audio, and a transmit buffer length in milliseconds. The local ports are chosen at random for each session, from 50100 to 54999 for CI-V and from 55000 to 59999 for audio, so that stale packets addressed to a previous session are not mistaken for current traffic.

The radio replies with a status packet of 80 bytes, in which the CI-V port and audio port of the radio are given in big-endian form at offsets 42 and 46 in hexadecimal. The client then establishes the CI-V and audio streams to those ports by the procedure of Section 4.3. The complete exchange is summarised in Figure 7. The numbers attached to the packets in that figure are of two kinds. The values 03, 04 and 06 on the handshake packets are packet types, since those packets consist of the header alone and are distinguished only by their type. The values written with the prefix 0x are lengths in bytes, so that 0x80 denotes the login packet of 128 bytes and 0x60 its reply of 96 bytes. All of the longer control packets carry the type 00 for data, and both wfview and WaveDeck therefore recognise them by their length. The final exchange carries no number because it stands for the whole handshake repeated on the CI-V and audio ports. Pings, idle packets and retransmission requests are omitted from the figure for clarity.

![Figure 7](figures/fig03-sequence.png)

*Figure 7. Sequence of packets from the first probe to the opening of the CI-V and audio streams.*

### 4.7 The CI-V stream

Before CI-V frames are exchanged, the CI-V stream is opened by a packet of twenty-two bytes carrying the code 01C0 and a magic byte of 04. That packet is repeated every 0.1 s until data is received. Each CI-V data packet then consists of a header of twenty-one bytes followed by the CI-V frame. The header holds the value C1 at offset 10, the length of the CI-V data as a little-endian number at offset 11, and a CI-V sequence number in big-endian form at offset 13 [3]. A closing packet with a magic byte of 00 is sent at disconnection.

It was found during development that the radio ends the session after a few seconds if the audio stream is not also established, even when no audio is wanted. The audio stream is therefore always opened.

### 4.8 The audio stream

Audio packets consist of a header of twenty-four bytes followed by samples. An identifier is held at offset 10, a big-endian sequence number at offset 12 and a big-endian length at offset 16 [3]. The identifier takes the value 0080, except that 9781 is used when the length of the audio data is A0 in hexadecimal, as in wfview. The codec values recognised are 01 for mu-law, 02 for unsigned 8-bit PCM and 04 for signed 16-bit little-endian PCM [3]. WaveDeck requests codec 04 in both directions. Transmitted audio is divided into blocks of 320 bytes, each of which holds 20 ms of audio at 8 kHz.

Received audio packets are put back in the order of the sequence numbers in their common header before they are played, recorded or decoded. A packet lost on the wireless link is requested again as described in Section 4.4, and the copy arrives after packets that followed it. If packets were passed on as they arrived, the lost samples would be omitted and the late ones inserted in the wrong place. The timing of the audio would then be shifted without any audible gap, which corrupts any packet-radio frame being received at the time, since a gap of 20 ms holds a whole number of cycles of both tones and is therefore not apparent in the audio. Packets that arrive in order are passed on at once, so that no delay is added in the usual case. When one is missing, up to twelve later packets, or 240 ms of audio, are held, and the missing packet is requested at once rather than at the next periodic check. A shorter wait of four packets was found to be too brief, since in a minute of operation seven packets were replaced by silence and their copies all arrived afterwards. If the missing packet arrives meanwhile it is put in its place, and otherwise it is counted as lost and replaced by silence of the usual length, so that the timing of the audio that follows is preserved. A copy that arrives after its place has been filled with silence is counted as late and discarded. A copy of a packet that has already been played is discarded without being counted, since it arises when a packet that was only delayed has been requested again. Sequence numbers taken by idle packets carry no audio and are passed over without being counted. The numbers of lost and late packets since the connection was made are shown on the Packet screen and written to the console.

---

## 5. Software architecture

### 5.1 Layered structure

The software is divided into four layers, each of which depends only on the layer immediately below it. The arrangement is summarised in Table 4.

*Table 4. Layers of WaveDeck, from the screen downward.*

| Layer | Folder | Responsibility | Interface offered upward |
|---|---|---|---|
| Graphical interface | GUI | Views, keyboard map, audio playback, microphone | none |
| Radio control | Radio | Command queue, polling, radio state, safeguards | RadioController, RigState |
| CI-V codec | CIV | Meaning of CI-V frames, without state | CIVCodec, RadioCommand, RadioMessage |
| Transport | Transport | Icom network protocol over UDP | RadioLink |
| Packet (beside the others) | Packet | Software TNC, APRS encoding and decoding | PacketReceiver, AFSKModulator, AX25Frame, APRSReport |

The transport layer conveys CI-V bytes and audio samples between the radio and the host without interpreting them. The codec layer converts commands into bytes and bytes into messages. The radio control layer maintains a model of the state of the radio, schedules commands and enforces the transmit safeguards. The graphical layer presents that state and turns the actions of the operator into calls on the radio control layer. The layers and the principal modules within them are illustrated in Figure 8.

![Figure 8](figures/fig08-layers.png)

*Figure 8. The four stacked layers of the software, the Packet layer beside them, and the interfaces between them.*

A fifth layer, named Packet, is placed beside the other four rather than among them. The software TNC and the APRS encoder and decoder are held in it, and since both operate on audio samples and frames alone, the layer is independent of every other part of the program. The received audio is passed to it by the graphical layer, and the frames and stations that it returns are displayed there. Its independence is enforced by the same script that checks the other boundaries.

The layers share a single build target, so that the source can be placed unchanged into a Swift Playgrounds project. Their boundaries are therefore enforced by a script, app/scripts/check-layers.sh, which reports any file that refers to any layer other than the one directly beneath it. The one deliberate exception is the file GUI/RadioStore.swift, in which the network link is created and handed to the radio controller. A link of another kind, such as Bluetooth or USB, could be substituted at that point without changes elsewhere, and a different Icom radio could be supported by the addition of a new radio profile.

### 5.2 Concurrency

Network input is received on a background dispatch queue. All radio state, the command queue and the user interface are confined to the main actor, and incoming data is transferred to the main thread in order of arrival. Callbacks that cross between threads are declared Sendable, and the source compiles without error under the strict concurrency checking of Swift 6 as well as under Swift 5.

### 5.3 The command queue

CI-V is a request and response protocol, and the radio responds poorly when commands arrive faster than they can be answered. Commands are therefore placed on a queue and sent one at a time. The next command is sent only when the reply to the present one has been received or when 0.5 s has elapsed without a reply. A read request is not queued twice. A newer set command replaces an older queued command of the same kind, so that rapid movement of a control results in the transmission of the latest value only.

The frequency, mode and receiver levels are read once a second. Scope settings are read every fifth poll. Meters are read four times a second, the S-meter during reception and the power, SWR and ALC meters during transmission. A level that has just been set by the operator is not overwritten by a poll for a short settling period, so that a slider does not jump back while the radio is still responding. Frequency reports received within 0.8 s of a change made by the application are likewise disregarded, so that a held key steps the frequency evenly. The passage of a single tuning step through the layers is traced in Figure 9.

![Figure 9](figures/fig09-command.png)

*Figure 9. Path of a tuning command to the radio and of the reply back to the screen.*

### 5.4 Updating the display

Two rules govern the interaction between interface controls and the radio, and both were adopted after defects were observed during development. First, the list of items in any picker whose selection reflects the state of the radio is held constant while the picker is displayed. On macOS a menu or segmented control records its selection by position, and a change in the number of items was found to cause the control to select a different value by itself and to send it to the radio. Second, actions arising from interface controls are passed to the radio controller on the next pass of the main run loop, never during the drawing of the screen, and a control that merely reports the value it was given sends nothing. Without those precautions the change in radio state produced by one command could provoke a redraw, the redraw could provoke a further command, and the application could become unresponsive.

---

### 5.5 Implementation

The application is written entirely in Swift, with the interface in SwiftUI, and it depends on no third-party packages. The network protocol is built on the Network framework of Apple, audio on AVFoundation, the keychain is reached through the Security framework, the map of APRS stations is drawn with MapKit, and the position for APRS beacons is taken from the GPS of the radio or from Core Location. The source comprises about 11,100 lines in 73 files, of which about 8,550 are code and the remainder comments and blank lines, and it defines some 190 types. The graphical layer is the largest at about 4,450 lines of code, followed by the transport layer at about 1,300, the radio control layer at about 1,150, the codec layer at about 850 and the packet layer at about 750. The graphical layer is the largest because it holds the views, the keyboard map and the handling of audio, whereas the codec layer consists only of pure functions that translate between commands and bytes. A single multiplatform target builds the application for iPadOS 17 and macOS 14 or later, and the same files can be compiled in Swift Playgrounds. Eighty-nine unit tests accompany the source, as described in Section 8.

### 5.6 The software TNC

A terminal node controller, or TNC, is the modem and framing device that connects a radio to packet software. In WaveDeck both halves are implemented in software, in the Packet layer, which uses no other layer of the application. The receiving half is described first, together with the recordings with which it was developed and the comparison by which it was evaluated. The transmitting half and the rules of access to the channel are described after it.

#### 5.6.1 Reception

The receiver is illustrated in Figure 10, and its stages and their constants are listed in Table 5. Audio is delivered by the radio at 16 kHz by default, or at 8 kHz when the option High-quality audio is cleared, as described in Section 2.4, and the 16-bit samples are scaled to the range −1 to +1. Every stage is defined in seconds and hertz rather than in samples, so that the same receiver serves either rate and any higher one. The audio is processed one sample at a time, and a frame is reported as soon as its closing flag has been received, so that no delay is added beyond the frame itself.

![Figure 10](figures/fig15-decoder.png)

*Figure 10. The receiver of the software TNC, with two paths of nine slicers each.*

*Table 5. Stages of the receiver and their constants.*

| Stage | Operation | Constants |
|---|---|---|
| Input | 16-bit PCM from the radio, scaled to ±1 | 16 kHz by default, or 8 kHz |
| Band-pass filter, second path only | FIR filter, difference of two ideal low-pass responses, windowed | 900 to 2500 Hz, 8 ms, Hamming window, 129 taps at 16 kHz and 65 at 8 kHz |
| Tone correlators | Quadrature correlation over a sliding window, then magnitude | 1200 and 2200 Hz, 1.125 ms (18 samples at 16 kHz, 9 at 8 kHz) |
| Normalisation | Each amplitude divided by its own peak | Peak rises by 0.3 of the difference per sample and decays with a time constant of 0.5 s |
| Slicers, nine per path | v = m − g·s, mark if v > 0 | g from −3 to +9 dB in steps of 1.5 dB |
| Bit clock, one per slicer | Phase accumulator, corrected at each change of decision | 1200 bit/s, correction of 0.3 towards mid-bit |
| NRZI decoding | Same tone 1, change of tone 0 | |
| HDLC decoding, one per slicer | Flags, removal of stuffed zeros, abort, length, FCS | 18 to 400 bytes, CRC-16 with polynomial x^16 + x^12 + x^5 + 1 |
| Repair, one per slicer | One or two of the least reliable tones inverted after a failed FCS that followed a preamble | 12 candidates, at most 78 attempts, addresses, UI frame and characters checked |
| Duplicates | Equal frames reported once | Within half the duration of the frame |
| AX.25 | Addresses, control byte, protocol identifier, information field | 2 to 10 addresses |
| APRS | Report chosen by the data type identifier | Positions, Mic-E, objects, items, messages, status, third-party traffic |
| Busy channel | Flags heard by the 0 dB slicers | Three flags within 120 bits |

The audio is divided between two paths. On the first it is used as received. On the second it is passed through a band-pass filter with a finite impulse response, which passes 900 to 2500 Hz. The filter is formed as the difference of two ideal low-pass responses, with cut-off frequencies of 2500 Hz and 900 Hz, truncated to 8 ms and shaped by a Hamming window. It therefore has 129 taps at 16 kHz and 65 at 8 kHz, the number being made odd so that the response is symmetric, and it delays the audio by 4 ms, a delay that is common to every frame on that path and is of no consequence. The filter removes the noise below 1 kHz that an FM receiver produces when the squelch is open or the signal is weak. The unfiltered path is retained because the filter also alters the tones slightly, and some packets are decoded on one path only.

On each path the two tones of the Bell 202 modem, at 1200 and 2200 Hz, are measured by quadrature correlation. The audio is multiplied by the cosine and by the sine of an oscillator at each frequency, and each of the four products is summed over a sliding window of 1.125 ms, which is 18 samples at 16 kHz and 9 at 8 kHz. The sums are kept as running totals, to which the newest product is added and from which the oldest is subtracted, so that the work per sample does not depend on the length of the window. The amplitude of each tone is the square root of the sum of the squares of its two totals, and it is therefore independent of the phase of the received tone. The window is a little longer than one bit, which lasts 0.83 ms. Over 1 ms the two tones differ by exactly one cycle and are therefore separated cleanly, and the additional length averages out noise.

Each amplitude is then divided by its own peak. The peak follows a rising amplitude by 30 per cent of the difference at each sample, and otherwise decays exponentially with a time constant of 0.5 s. A difference in level between the tones, known as twist, is thereby largely removed. Twist arises because high audio frequencies are emphasised before modulation and attenuated again after demodulation, by amounts that differ from one station to another. It is increased further when the received signal is restricted by a narrow intermediate-frequency filter, which attenuates the 2200 Hz tone more than the 1200 Hz tone.

The two normalised amplitudes are compared in nine slicers on each path. A slicer with a gain of G decibels forms v = m − g·s, where m and s are the normalised amplitudes at 1200 and 2200 Hz and g = 10^(G/20), and it decides on the mark tone of 1200 Hz when v is positive and on the space tone of 2200 Hz otherwise. The gains run from −3 dB to +9 dB in steps of 1.5 dB, further on the positive side because a weak 2200 Hz tone is the more common case. When the noise is strong the peaks are set largely by noise, so that some twist remains after normalisation, and that remainder is then usually matched by one of the gains. This is the method of multiple slicers described by Langner for Dire Wolf [19]. Since the tones are measured once on each path, the eighteen slicers add little to the work of the receiver.

Each slicer has its own bit clock, a digital phase-locked loop. A phase advances by 1200/f at each sample, f being the sampling rate, and a bit is taken whenever the phase reaches 1, the phase then being reduced by 1, so that the decision of the slicer at that sample is the tone of the bit. A change of decision should fall midway between two such instants, at a phase of 0.5, and whenever one is observed the phase φ is replaced by φ − 0.3(φ − 0.5), which moves the instant of sampling 30 per cent of the way towards the middle of the bit. The loop locks within a few transitions of the preamble, and it follows a transmitter whose rate differs from 1200 bit/s by up to about one per cent.

The sampled tones are decoded from NRZI, each tone being compared with the one before, so that the same tone gives 1 and a change of tone gives 0. The bits are passed to an HDLC decoder belonging to the slicer, which counts consecutive ones. A zero that follows five ones is a stuffed bit and is removed. A zero that follows six ones completes a flag, which closes the frame in progress and opens the next, since the closing flag of one frame may also open the next. Seven ones abort the frame, as does a frame that grows beyond 400 bytes. When a flag closes a frame, the seven bits of the flag that had been taken into it are removed, and the frame is retained only if the remaining bits form a whole number of bytes, at least 18, which is the length of the shortest frame with two addresses, a control byte, a protocol identifier and a frame check sequence. The bytes are assembled with the least significant bit first. The frame check sequence is computed over all but the last two bytes as CRC-16 with the reflected polynomial 8408 in hexadecimal, which is x^16 + x^12 + x^5 + 1, an initial value of FFFF and an inverted result, and it is compared with the last two bytes, taken with the low byte first [15]. A frame whose check fails is passed to the repair described next if it followed a preamble, and is otherwise discarded.

A wrong decision of tone inverts two adjacent bits after NRZI decoding, and most frames that fail on every slicer have only one to three such errors, as Section 5.6.4 shows. Each slicer therefore keeps its decisions since the last flag, together with their margins, the magnitude of v at the instant of sampling, which measure how reliable each decision was. When a frame fails its check, and the flags heard before it amounted to a preamble of three flags within 120 bits, the twelve decisions with the smallest margins, other than the last of the frame, are taken as candidates. They are inverted singly and in pairs, 78 combinations in all, in the order of the sum of their margins, and after each inversion the bits are decoded from NRZI, unstuffed and checked again. The first combination that yields a correct frame check sequence is accepted, provided that every address consists only of capital letters, digits and spaces, that there are between two and ten addresses, that the frame is an unnumbered information frame without a layer 3 protocol, with a control byte of 03 and a protocol identifier of F0 in hexadecimal, as every APRS frame is, and that its information field contains only characters found in APRS reports: printable ASCII, the characters of Mic-E encoding, line feed, carriage return and five other byte values, the test that Dire Wolf applies after its own repair. Since repair is attempted only after a failed check that followed a preamble, it adds little to the work of the receiver.

A transmission is usually decoded by several of the eighteen slicers, which complete it within a few bits of one another. A frame is therefore discarded if the same bytes have been reported within half the duration of the frame itself. In earlier versions the interval was 2 s, but stations, and some digipeaters in particular, often send a frame twice in immediate succession, and such copies, which are separated by one frame length, were then reported only once, as described in Section 5.6.4. Each copy is now reported, as it is by Dire Wolf. A repeated APRS message is still shown only once, since repeats are recognised by the handling of messages described in Section 7.9.

The address field of the frame is then read seven bytes at a time. Each address holds six characters of the call sign, each shifted left by one bit and padded with spaces, followed by a byte that holds the secondary station identifier (SSID) in bits 1 to 4, the bit that marks a digipeater as having repeated the frame in bit 7 and, in bit 0, a mark on the last address. A frame with fewer than two addresses or more than ten, or with nothing after them, is discarded. A control byte follows, and in information frames and unnumbered information (UI) frames a protocol identifier follows it, the remainder forming the information field. A UI frame is interpreted as an APRS report according to the first byte of its information field, the data type identifier [16]. Positions without a timestamp (! and =) and with one (/ and @), Mic-E reports (` and ', and two older identifiers), objects (;), items ()), messages (:) and status reports (>) are recognised, and third-party traffic (}) is unwrapped and attributed to its original sender. Positions are read either in the uncompressed form of degrees and decimal minutes, in which spaces that indicate position ambiguity are taken as zeros, or in the compressed form of base-91 characters, and a course and speed are read where they are present. A report of any other kind is shown as text.

Whether a packet is being heard, which governs access to the channel as described in Section 5.6.6, is judged from the slicers at 0 dB alone, so that the additional slicers do not cause the channel to be judged busy more often. The channel is regarded as busy when either of those slicers has heard three flags within the last 120 bits, and it remains busy until the frame that follows ends or is aborted.

A modulator of the same design is included, so that test signals can be generated, and the chain has been exercised with such signals to which noise and twist were added. At 8 kHz every frame was decoded at a signal-to-noise ratio of 10 dB measured across the whole audio band, and about half at 6 dB, while at 16 kHz every frame was decoded at 6 dB. Differences of up to one per cent in the bit rate of the transmitting station were tolerated. The receiver follows the published specifications [15], [16], and no code was taken from other packet software.

#### 5.6.2 Development with recorded packets

The receiver was refined with packets recorded through WaveDeck from the IC-705 on 145.175 MHz, the APRS frequency in Australia. A change was retained only if more of the recorded packets were decoded with it and no false frame was produced from the noise in the recordings. With a correlation window of one bit, which is only seven samples at 8 kHz, the low-frequency noise of the receiver entered the measurement of the 1200 Hz tone, and a strong packet from VK2RAG-1 could not be decoded. It is decoded with the window of 1.125 ms. Two weaker packets from VK2RHR-1, a more distant digipeater, were decoded only after the band-pass path had been added. A telemetry frame from the same station, received with the squelch open and with its 2200 Hz tone 5 dB below its 1200 Hz tone, was decoded by neither path until the slicers had been added. It is decoded by the slicers between +1.5 dB and +4.5 dB. Those short recordings have since been replaced among the unit tests by a single recording, made at 16 kHz on the evening of 15 December 2026 and cut from ten minutes to the 25 s around its packets, which holds ten frames from six stations: digipeaters near and far, among them VK2RAG-1 and VK2RHR-1, bush fire objects passed on as third-party traffic, a weather station and a handheld station. All ten must be decoded, from the recording and from a version reduced to 8 kHz, so that any later change that loses one of them is detected. Two of them, and one at 8 kHz, are decoded only with the repair of a tone described in Section 5.6.1. Dire Wolf decodes nine of the ten with its demodulator A+, and all ten with its repair of single bits.

#### 5.6.3 Comparison with Dire Wolf

The receiver was compared with Dire Wolf, the software TNC by Langner [20], which is commonly taken as the reference for the decoding of packets with a sound card. Its program atest, which decodes recorded audio, was built from the current source and applied to the six full recordings with the default demodulator for 1200 baud, which itself uses multiple slicers. It was run both without and with the repair of single-bit errors, in which a frame that fails its check is tried again with each bit inverted in turn. The results for WaveDeck were obtained with a model of the receiver written in Python that follows the Swift code step by step. They are listed in Table 6.

*Table 6. Packets decoded from six recordings made with the IC-705.*

| Recording | Station | Packets | Dire Wolf | Dire Wolf with repair of one bit | WaveDeck |
|---|---|---|---|---|---|
| 17:01 | None, noise only | 0 | 0 | 0 | 0 |
| 17:15 | VK2RAG-1 | 1 | 1 | 1 | 1 |
| 17:37 | VK2RHR-1, weak | 2 | 2 | 2 | 2 |
| 17:47 | VK2RHR-1, tones unequal | 1 | 0 | 1 | 1 |
| 19:52 | VK2UNI-1, weak | 1 | 0 | 0 | 0 |
| 19:58 | VK2UNI-1, weak | 1 | 0 | 0 | 0 |
| Total | | 6 | 3 | 4 | 4 |

The same four packets were decoded by WaveDeck and by Dire Wolf with repair. The telemetry frame was recovered by Dire Wolf only through the repair of a bit, which WaveDeck did not then perform, whereas in WaveDeck it is recovered by the slicers alone. The two packets from VK2UNI-1 were decoded by neither, even when Dire Wolf was permitted to alter up to four bits and when each of its other demodulators was tried. In both, a preamble of about 0.8 s was received cleanly, but the data that followed held far more errors than any repair could correct. During their data the tones of those packets stood only a few decibels above the noise of the receiver, whereas those of the packets that were decoded stood about 6 to 7 dB above it. The ratio of tone to noise also falls between preamble and data in packets that are decoded, since a preamble consists largely of a single tone while data spread energy towards lower frequencies, so that such a fall is not by itself evidence of fading. A strong packet from a nearby handheld station, recorded later the same evening, was decoded by both receivers without difficulty, and the failures are therefore attributed to weak signals rather than to the receiver. Packets recorded later in the evening with the widest filter and a sampling rate of 16 kHz were likewise too weak to be decoded by either, and the influence of those two settings remains to be measured. Six recordings are too few for the two decoders to be ranked, and a longer comparison is described in Section 5.6.4. Dire Wolf is distributed under the GNU General Public License. It was only run for comparison, and none of its code is used in WaveDeck.

#### 5.6.4 Comparison on the WA8LMF test recordings

A longer comparison was made with the TNC Test CD of WA8LMF [22], which is the usual benchmark for software TNCs. Its audio was taken from the discriminator of an FM receiver, that is, without de-emphasis. Track 1 holds 40 minutes of APRS traffic on 144.39 MHz in Los Angeles at the evening rush hour, shortened to about 26 minutes by the removal of silences, and it contains collisions, signals with too much or too little deviation and packets in rapid succession. Track 2 holds the same audio with the de-emphasis of a typical receiver, as found at its speaker output. Track 3 holds a single Mic-E packet repeated 100 times, and Track 4 holds about ten minutes of beacons from a mobile station driving 8 to 10 miles from the receiver, with flutter, multipath and loss of quieting. Tracks 5 to 7 hold an alternating pattern of the two tones, flat, pre-emphasised and de-emphasised, for the alignment of TNCs, and contain no frames. Each track was decoded at the rate of the CD and after conversion to a single channel at 16 kHz and at 8 kHz, the two rates at which audio is delivered by the IC-705.

Dire Wolf 1.8.2 was run with its default demodulator, with the demodulator A+, the best of those offered for 1200 baud, and with A+ together with the repair of single-bit errors. For WaveDeck the receiver was translated into C, in a copy that follows the Swift code step by step and decodes the same frames as the Swift receiver from every recording made with the IC-705, so that a track could be decoded in a few seconds. A second program, built on the same copy, holds the experiments described below. The frames decoded by Dire Wolf with A+ were also printed in full, and each was sought among the frames of every WaveDeck slicer, so that the two decoders could be compared frame by frame as well as by count. The programs, the scripts that repeat every measurement and their results are kept in the folder aprs-tests of the repository.

The comparison revealed a fault in the rule by which duplicates were removed. Equal frames within 2 s had been reported once, but about 20 frames on each of Tracks 1 and 2 had been sent twice in immediate succession, 17 of them by the digipeater W6SCE-10, and Dire Wolf reports both copies. Those frames had therefore been decoded by WaveDeck and then discarded, and the earlier impression that the frames of W6SCE-10 were poorly decoded had arisen in the same way. Since the slicers that decode one transmission complete it within a few bits of one another, the interval was reduced to half the duration of the frame, as described in Section 5.6.1. No transmission was then reported twice: no frame reported by WaveDeck alone had a copy of the same bytes within 3 s. The results with the new rule are listed in Table 7, without repair and with the repair of up to two tones that the receiver now performs. With the former rule, and without repair, WaveDeck had decoded 994 and 991 frames from Track 1 and 985 from Track 2 at either rate.

*Table 7. Frames decoded from the WA8LMF TNC Test CD. WaveDeck repairs up to two tones, as described in Section 5.6.1.*

| Track | Audio | Sampling rate | Dire Wolf | Dire Wolf, A+ | WaveDeck without repair | Dire Wolf, A+ with repair of one bit | WaveDeck |
|---|---|---|---|---|---|---|---|
| 1 | Flat | 44.1 kHz | 1005 | 1015 | 1011 | 1031 | 1024 |
| 1 | Flat | 16 kHz | 1002 | 1015 | 1014 | 1032 | 1024 |
| 1 | Flat | 8 kHz | 978 | 1008 | 1011 | 1024 | 1026 |
| 2 | De-emphasised | 44.1 kHz | 983 | 1002 | 1006 | 1017 | 1021 |
| 2 | De-emphasised | 16 kHz | 980 | 996 | 1005 | 1014 | 1019 |
| 2 | De-emphasised | 8 kHz | 923 | 986 | 1005 | 1004 | 1015 |
| 3 | Flat, one packet | 16 and 8 kHz | 100 | 100 | 100 | 100 | 100 |
| 4 | Flat, mobile | 44.1 kHz | 102 | 107 | 105 | 111 | 110 |
| 4 | Flat, mobile | 16 kHz | 99 | 108 | 105 | 111 | 110 |
| 4 | Flat, mobile | 8 kHz | 98 | 105 | 103 | 110 | 110 |

Without repair, WaveDeck decoded within one frame of Dire Wolf with A+ from Track 1 at 16 kHz and three frames more at 8 kHz, and it decoded 9 and 19 frames more than A+ from the de-emphasised Track 2, whose audio resembles that of the speaker output of a receiver. Track 4 is the only track on which A+ remained ahead, by three frames at 16 kHz and two at 8 kHz. A reduction of the rate from 16 kHz to 8 kHz cost WaveDeck at most three frames, whereas Dire Wolf with its default demodulator lost 24 frames on Track 1 and 57 on Track 2. When the receiver without repair was reduced to a single slicer at 0 dB without the band-pass filter, 984 frames were decoded from Track 1, 957 from Track 2 and 91 from Track 4 at 16 kHz, so that the slicers and the filtered path together add 30, 48 and 14 frames, nearly all of them through the filtered path. An extension of the slicers to gains of −6 dB brought no further frames, since most of the twist on these tracks is removed by the normalisation of the tones.

The frames decoded by A+ and by no slicer of WaveDeck numbered 6, 5 and 3 at 16 kHz on Tracks 1, 2 and 4, and 6, 0 and 4 at 8 kHz, 24 in all, while 5, 14 and 0 frames at 16 kHz, and 9, 19 and 2 at 8 kHz, were decoded by WaveDeck alone. For each missed frame, the true bits were taken from Dire Wolf and aligned by edit distance with the stream of tones of every slicer. In 21 of the 24 frames the best slicer had kept the bit timing and erred in one to three tones only, each wrong tone inverting two adjacent bits after NRZI decoding, and in the other three a single bit had been gained or lost. Among the failures of single slicers on frames that another slicer decoded, by contrast, more than half are such clock slips, and five changes to the bit clock were therefore tried: interpolation of the instant of each change of tone between samples, hysteresis on the changes that move the clock, the rejection of changes lasting less than a fifth of a bit, and the separate gains used by Dire Wolf while a frame is being received and while one is being sought, switched either by the preamble or by the timing of recent changes. They reduced the slips of single slicers by up to half but changed the count of frames by no more than four, in no consistent direction, since the slips of one slicer are almost always covered by another. The bit clock was therefore left unchanged, and the variants were not kept in the test programs.

The missed frames are of the kind that the repair of tones can recover, and repair was therefore added to the receiver, as described in Section 5.6.1. It added 10 to 14 frames per file on Tracks 1 and 2 and 5 to 7 on Track 4, as listed in the last column of Table 7. WaveDeck is then ahead of Dire Wolf with A+ and the repair of single bits on three of the four files of Tracks 1 and 2, by 2 to 11 frames, level with it on Tracks 3 and 4 within one frame, and behind it by 8 frames only on Track 1 at 16 kHz. Repair carries a risk of accepting a corrupted frame whose check happens to be satisfied, and every repaired frame was therefore examined. Of 207 frames repaired on the six files, 181 were also decoded by Dire Wolf with repair, and 21 others were confirmed by the same text decoded in another of the files or by the checksum of an NMEA sentence. Four of the remaining five are a single Mic-E frame that was repaired to the same bytes from four versions of the audio, flat and de-emphasised at 16 and 8 kHz, which a false repair would be most unlikely to do. The last, a beacon on Track 4, reports a position that lies between those of the beacons before and after it, and it cannot be confirmed or refuted. No frame was produced from 30 minutes of white noise at either rate, in about 15,000 attempts at repair at each. The requirements of an unnumbered information frame and of APRS characters changed none of these results, but they reduce the risk of a false frame at little cost. When the ten packets of the recording among the unit tests were sent through a simulated FM link with RF noise at many levels, 8,400 packets in all, WaveDeck produced two false frames with repair and one without it, and Dire Wolf six with its repair of single bits, all of them near the threshold.

The decoders were also compared on weak signals. The ten packets of the recording among the unit tests were sent through a simulated FM link. The recorded audio was pre-emphasised again and modulated a carrier with a peak deviation of 3 kHz during the time for which each station had transmitted, white noise was added at a chosen ratio of carrier to noise in an IF bandwidth of 12 kHz, and the result was demodulated by a discriminator, de-emphasised and delivered at 16 kHz, as by the radio. Without noise the link returns the recorded audio. Forty sets of noise were drawn at each ratio, so that each point of Figure 11 rests on 400 packets. Owing to the threshold of FM, the decoders pass from nearly every packet to almost none within about 4 dB. Half of the packets were decoded at a carrier-to-noise ratio of about 7.2 dB by WaveDeck, 7.3 dB by Dire Wolf with A+ and the repair of single bits, 7.9 dB by Dire Wolf with A+ alone and 8.0 dB by WaveDeck without repair. The advantage of about 0.7 dB over A+ is therefore owed to repair, since near the threshold the noise arrives as clicks that disturb every slicer alike. Above the threshold WaveDeck decoded 98 per cent of the packets at 10 dB, against 95 per cent for Dire Wolf with repair. For a receiver noise figure of 5 dB, which is assumed, a ratio of 7 dB corresponds to about −121 dBm at the antenna. The link has no fading and does not reproduce the IF filter of the IC-705, so the results compare the decoders rather than predict the range of a station.

![Figure 11](figures/fig18-rf-sweep.png)

*Figure 11. Packets decoded from the ten packets of the unit-test recording after a simulated FM link with RF noise, 400 packets per point. The upper scale assumes a receiver noise figure of 5 dB.*

#### 5.6.5 Transmission

The transmitting half reverses the chain. A frame is given its frame check sequence, stuffed with zeros, preceded by a run of flags and followed by three more, coded by NRZI and converted into tones of continuous phase. The opening flags, whose duration is set by the transmit (TX) delay of 300 ms by default, give the radio time to key up and give other receivers time to open their squelch and lock to the bit timing. The audio is handed to the transport layer as a single clip, which is paced out at 20 ms per packet like speech but is never shortened, whereas old live audio may be discarded to keep the delay short. The transmitter is keyed before the clip is sent and released once the clip has been played, allowing for the reserve of the pacer and the transmit buffer of the radio, and every safeguard of Section 7.7 remains in force throughout.

#### 5.6.6 Access to the channel

Access to the channel follows the p-persistent carrier sense multiple access (CSMA) rule of packet radio. A frame is held while a packet is being heard, and when the channel is clear it is sent with a probability of 0.63 in each slot of 100 ms, so that stations waiting for the same packet to end do not all transmit at once. Whether a packet is being heard is judged by the receiver from the flags it detects. Three flags within 120 bits mark the start of a packet, and the channel is then regarded as busy until that frame ends or is aborted. In simulation the channel was found busy throughout every packet, from shortly after its opening flags, and never in silence, while noise from an open squelch was taken for a packet in about five per cent of intervals of 20 ms, which delays a transmission by no more than a slot. A frame that cannot be sent within 15 s is abandoned.

## 6. Installation

### 6.1 Obtaining the source from GitHub

The source of WaveDeck is distributed through the GitHub repository [github.com/phwl/wavedeck](https://github.com/phwl/wavedeck), on the branch named main. The application is held in the folder named app, and the documentation in the folder named doc, both at the top level of that repository. A copy can be obtained without any Git tools. The repository page is opened in a web browser, the Code button is pressed and Download ZIP is chosen, after which the downloaded archive is expanded by opening it in the Finder. A clone may be made instead with Git, or with the command Clone Git Repository in the Source Control menu of Xcode, into which the address of the repository is pasted. A clone has the advantage that later revisions can be fetched with a single pull. In either case the project file is found at app/WaveDeck.xcodeproj within the copy, and the build proceeds as described in Section 6.3. The whole procedure is summarised in Figure 12. The contents of the repository are listed in Table 8. The Swift source is divided into one folder for each layer described in Section 5, so that the code of each layer can be found and changed in one place.

WaveDeck is distributed under the MIT License, the same licence as kappanhang [4]. The software may therefore be used, copied, modified and redistributed freely, provided that the copyright notice and the licence text are retained, and it is supplied without warranty of any kind. The licence text is held in the file LICENSE at the top level of the repository, and the licence of the material taken from kappanhang is held in the folder LICENSES.

*Table 8. Contents of the repository, with paths given from its top level.*

| Path | Contents |
|---|---|
| app/WaveDeck/App | Entry point of the application |
| app/WaveDeck/Transport | RS-BA1 network protocol over UDP |
| app/WaveDeck/CIV | CI-V codec |
| app/WaveDeck/Radio | Radio control and the model of the state of the radio |
| app/WaveDeck/GUI | SwiftUI views, audio playback and capture, keyboard map, packet screen |
| app/WaveDeck/Packet | Software TNC and APRS encoding and decoding |
| app/WaveDeck.xcodeproj | Xcode project with a single multiplatform target |
| app/Info.plist | Texts of the permission requests |
| app/WaveDeckTests | Unit tests, 89 in all, with a recording of ten APRS packets |
| README.md | Overview, quick start and acknowledgements |
| doc/MANUAL.md | This manual |
| doc/WaveDeck-overview.pptx | Overview presentation |
| doc/figures | Figures as images and as editable drawings, with the scripts that draw them |
| app/scripts | Checks of layer boundaries and bracket balance |
| aprs-tests | Tests of the APRS decoder: a copy of the receiver in C, the experiments and scripts of Section 5.6.4, and their results |
| LICENSE | Licence of WaveDeck, the MIT License |
| LICENSES | Licence texts of third-party material |

![Figure 12](figures/fig12-install.png)

*Figure 12. Installation from the GitHub repository, with the Swift Playgrounds alternative.*

### 6.2 Preparation of the radio

The wireless interface of the IC-705 is configured from the menu MENU, SET, WLAN Set. Under SET, WLAN Set, Connection Type, the radio may either be joined to an existing wireless network, in station mode, which is also called network mode, or be operated as an access point to which the iPad or Mac is joined directly. Under WLAN Set, Remote Settings, the Network Control function must be enabled and a Network User1 ID and password must be set [4]. The ports should be left at their defaults of 50001, 50002 and 50003. The CI-V address, found under SET, Connectors, CI-V, should be left at its default of A4. The Internet Access Line, also found under Remote Settings, should be left at its default of FTTH [4]. Under SET, Connectors, MOD Input, the settings DATA OFF MOD and DATA MOD select the source of transmit audio in voice and data modes respectively. Each may be set to MIC, USB, MIC and USB together, or WLAN [1], and audio sent from the application is used only when the relevant setting is WLAN [3][4]. These settings are read by the application after connection, and a warning is displayed in the transmit panel when either differs from WLAN. A button beside the warning sets both to WLAN through CI-V. The IP address of the radio should be noted.

Only one network client can be served by the radio at a time. Any other client, such as wfview, RS-BA1 or a similar application, must therefore be closed before WaveDeck is connected.

When the radio is operated as an access point, its address is fixed at 192.168.59.1 and cannot be changed [11]. The iPad or Mac must then hold an address in the range 192.168.59.2 to 192.168.59.254 with the subnet mask 255.255.255.0. If the device is found to hold a self-assigned address beginning 169.254, an address in that range is entered manually in the Wi-Fi settings of the device, with 192.168.59.1 given as the router. The connection type and the Network Control setting take effect only after the radio has been restarted. The settings required on the radio are summarised in Figure 13.

![Figure 13](figures/fig13-radio.png)

*Figure 13. Settings required on the IC-705 before the first connection.*

### 6.3 Building with Xcode

The project file app/WaveDeck.xcodeproj is opened in Xcode 16 or later. A development team is selected under Signing and Capabilities for the WaveDeck target, and the bundle identifier is changed if Xcode requests it. A free Apple account is sufficient for installation on devices owned by the developer. The application can be run on an iPad with iPadOS 17 or later, in the iPad simulator, or natively on a Mac with macOS 14 or later. The macOS build runs in the application sandbox, with outgoing and incoming network connections and audio input enabled through build settings.

Installation on an iPad requires a few further steps, which are needed only once. The iPad is connected to the Mac by cable and unlocked, and the prompt asking whether the computer is to be trusted is accepted. Once the iPad has been recognised by Xcode, Developer Mode is enabled on the iPad under Settings, Privacy and Security, Developer Mode, after which the iPad restarts. The iPad is then chosen by name as the run destination in the toolbar of Xcode, under iOS Devices. Care should be taken that neither My Mac, My Mac (Designed for iPad) nor a simulator is chosen instead, since the application would otherwise be built and run on the Mac. If the iPad is not listed, the iOS platform may first have to be installed under Xcode, Settings, Components. The first build for a device can take several minutes while support files are copied to the iPad.

When the application is first opened on the iPad, a message may be shown stating that the developer is untrusted. Applications signed with a personal Apple account are not trusted by iPadOS until the account has been approved on the device. The approval is given under Settings, General, VPN and Device Management, where the Apple account is selected under Developer App and Trust is tapped and then confirmed. The iPad must have access to the internet at that moment, because the signing certificate is verified with Apple. Approval therefore fails while the iPad is joined to the access point of the radio, and the usual wireless network should be joined for this step. The approval persists for as long as the same Apple account is used.

Once installed, the application runs on the iPad independently of the Mac, and it is launched from the home screen like any other application. When it is signed with a free Apple account, however, the installation remains valid for seven days only, after which the application is built and installed again from Xcode. A paid membership of the Apple Developer Program extends that period to one year. After the first installation, later builds can be sent to the iPad over the network rather than by cable, once Connect via network has been selected for the iPad under Window, Devices and Simulators in Xcode.

### 6.4 Building with Swift Playgrounds

The source is also suitable for Swift Playgrounds on the iPad or the Mac. A new App project is created, the template files ContentView.swift and MyApp.swift are deleted, and every Swift file from the folders App, Transport, CIV, Radio, Packet and GUI within app/WaveDeck is added. The capabilities Local Network and Microphone are added under App Settings, together with Network Connections when the playground is run on a Mac. The Info.plist file, the Xcode project, the tests and the scripts are needed only for Xcode and are ignored by Swift Playgrounds.

### 6.5 Permissions

Access to devices on the local network is subject to the local network privacy system of iPadOS and macOS [10]. The first attempt by the application to reach the radio causes a prompt to be displayed, and access must be allowed. If access has been refused, it can be restored under Settings, or System Settings on the Mac, in the Privacy and Security section, under Local Network [10]. A refusal typically shows itself as a report that the host is down or unreachable, even though the radio is operating normally. Microphone access is requested the first time that transmission is attempted.

---

## 7. Operation

The main window of the application is shown in Figure 14 as it appears on the Mac after reception of a two-metre repeater. Each row of controls is divided into groups that are kept together, and a group that does not fit on a line moves to the next, so that no control is cut off at any width. When the main window is less than 1000 points wide, which is the case on an iPad held upright and on an iPad held sideways with the Packet panel open, the frequency is given a line shared only with the tuning step and the mode menu, with the remaining tuning controls beneath it, and the scope mode and sweep speed are offered as menus rather than as rows of buttons. A wider window shows the mode buttons when there is room for them, and a menu otherwise, as in the figure. The spectrum and waterfall keep a height of at least 160 points however many lines the controls occupy, and the spectrum is made lower than its usual 110 points when the space is short, as on an iPad held sideways, so that the waterfall keeps most of it. More height is gained by hiding the row of scope settings, as described in Section 7.5. Since the figure was taken, the BSR and MEM buttons have moved from the band row to the tuning row beside the VFO button, and the volume to the connection bar, so that the band buttons have the full width. The radio settings occupy the upper part of the window, and the spectrum and waterfall occupy the lower part. The numbered regions are listed in Table 9, together with the subsection in which each is described.

![Figure 14](figures/fig14-interface.png)

*Figure 14. The main window tuned to the repeater on 146.875 MHz, with the scope centred on the tuned frequency and a span of ±5 kHz and the display paused after a transmission, the supply voltage of 12.5 V beside the transmit meters, and the regions numbered as in Table 9.*

*Table 9. Regions of the main window.*

| Number | Region | Section |
|---|---|---|
| 1 | Connection bar with the connection button, labelled Connected or Disconnected, whose arrow opens the connection details, followed by the buttons for the keyboard map, the Packet window and the scope settings, and now also the volume and, under the name of the radio, the supply voltage and current | 7.1, 7.5, 7.6, 7.7, 7.8 and 7.9 |
| 2 | Frequency display, with the marker that shows the tuning step | 7.2 |
| 3 | RIT offset and its controls | 7.4 |
| 4 | VFO button, now followed by the BSR and MEM buttons, repeater shift, here DUP− with an offset of 0.600 MHz, and the DATA switch | 7.2, 7.3 and 7.4 |
| 5 | Mode buttons, or a menu in a narrower window | 7.2 |
| 6 | Band buttons; in the figure also the BSR and MEM buttons and the volume, which have since moved to regions 4 and 1 | 7.3 and 7.6 |
| 7 | S-meter | 7.4 |
| 8 | Filter selector, the receiver functions P.AMP, ATT, AGC, NB, NR, AN and MN, and the DSP button | 7.4 |
| 9 | AF, RF and SQL levels | 7.4 |
| 10 | Transmit controls and the CW and AUDIO buttons; in the figure also the transmit meters, which are now shown in place of the S-meter while transmitting, and the supply meters, now under the name of the radio | 7.7 |
| 11 | Scope mode, span, reference level and sweep speed | 7.5 |
| 12 | Pause control and waterfall display settings | 7.5 |
| 13 | Spectrum, waterfall and the line that marks the tuned frequency | 7.5 |

### 7.1 Connection

A connection is made with the connection button at the left of the connection bar. At the right of the bar the model of the radio is shown once it has been identified at login, as described in Appendix A. The label of the button shows the state of the link, which is Disconnected, Connecting, Connected or Reconnecting, and the button is shown in red until the radio is connected and in green once it is. A connection is opened by pressing the button while it reads Disconnected and is closed, or a pending reconnection cancelled, by pressing it again. The IP address of the radio, the network user ID and the password are entered in a panel that is opened with the arrow beside the button, and that panel opens by itself when the application is first launched or when the button is pressed before the details are complete. On the iPad the panel is shown as a sheet, which keeps the fields above the on-screen keyboard and is closed with Done. The panel holds its own Connect or Disconnect button. Return in the password field makes the connection and closes the panel. The progress of the login and of stream negotiation is reported in the status text at the right of the bar and in the panel. Once connected, the status text is hidden, since it would only repeat the label of the button. When the option Remember password is selected, the password is stored in the system keychain against the address and user ID of the radio. When Connect automatically at launch is also selected, a connection is attempted with the stored details each time the application is launched. The option High-quality audio selects a sampling rate of 16 kHz for received audio, or 8 kHz when it is cleared, as described in Section 2.4. The password itself is never written to the diagnostic log, although its length is recorded so that stray characters can be detected.

If a connection that has previously succeeded is lost, it is re-established automatically after delays of 2, 4, 8 and 16 s, and every 30 s thereafter. A first connection that fails, whether made at launch or with the button, is likewise attempted again up to four times, since the radio may still be holding an earlier session. Automatic reconnection is not attempted after a refused login, or when the user ID or password cannot be used, so that the radio is not repeatedly presented with incorrect credentials. On the iPad the connection is released when the application is moved to the background, and it is restored when the application returns to the foreground. On the Mac the connection is released when the application quits, and the application quits when its main window is closed, the Packet window being closed with it. Without that release the radio holds the previous session for a time and turns away new logins, which had made several attempts necessary after the application was restarted.

### 7.2 Tuning

The operating frequency is shown in megahertz with a single decimal point and a space separating the hundreds of hertz, in the form 14.074 000. Tuning follows the convention of Icom radios. A digit of the frequency is tapped to make the place value of that digit the tuning step, and a small marker is displayed above the selected digit. The frequency is then changed by the minus and plus buttons, which repeat when held, by dragging vertically on the frequency display, or from the keyboard. As on the dial of the radio, the frequency is snapped to a multiple of the step, so that 14.074 350 increased by a step of 1 kHz becomes 14.075 000.

The frequency can also be set by tapping the spectrum or waterfall. The tapped position is converted to a frequency from the band edges of the current sweep and is rounded to the tuning step, or to 1 kHz if the step is coarser. A red line marks the frequency to which the radio is tuned.

The VFO button in the same row opens a panel for the two VFOs of the radio. Its label is VFO A or VFO B once a VFO has been chosen in the panel, SPLIT followed by the transmit frequency while split is on, and MEM followed by the channel number in memory mode. The A and B buttons select a VFO. A=B copies the selected VFO to the other, and A↔B exchanges the two VFOs. The frequency of the other VFO is shown in the panel. In split operation the radio receives on the VFO shown in the frequency display and transmits on the other. SPLIT switches split on and off. UP 1 and UP 5 set the other VFO to 1 kHz or 5 kHz above the receive frequency and switch split on, which is the usual arrangement when answering a station that listens above its own frequency. The radio provides no command that reports which VFO is selected, so neither A nor B is lit until one has been chosen in the panel. Split and the frequency of the other VFO are read every two seconds.

### 7.3 Bands

A row of buttons gives access to the amateur bands covered by the IC-705. When a band is selected, the frequency and mode last used on that band are restored, or a default frequency and mode are used if the band has not previously been visited. The band memory is preserved between launches of the application.

The BSR button opens the three band stacking registers of the current band. They hold the frequency, mode, filter and DATA setting of the radio's three most recent visits to the band, register 1 being the most recent, and a register is recalled by tapping it. The radio updates its registers when its own band keys are used, and the band buttons of the application keep their own memory as described above, so the two may differ.

The MEM button opens the memory channels of the radio. The channels of a group are read from the radio with Read, which sends one command for each of the hundred channels and takes a few seconds, and the channels that are not empty are listed with their frequency, mode and name. A channel is recalled by tapping it, which puts the radio into memory mode. Back to VFO returns to the VFO. The frequency and mode of the VFO are written into a channel with Store VFO. A channel known to hold a frequency, or not yet read, is replaced only after confirmation. Storing is refused in memory mode, since the radio writes the contents of the VFO rather than the frequency on the display. To store, the application selects the channel, which puts the radio into memory mode, returns to the VFO and then sends the write command. That sequence follows the CI-V reference guide [1] but has not yet been tried on a radio, and a store should be checked on the radio before the channel is relied on.

### 7.4 Receiver controls

The S-meter is updated four times a second. The bar is drawn green up to S9 and red above, and the reading is given in S-units or in decibels above S9 as described in Section 2.3. The AF, RF and SQL sliders set the audio gain, the RF gain and the squelch level of the radio, and the filter selector chooses among the three filters FIL1, FIL2 and FIL3 for the current mode. Each filter is drawn as the outline of its passband, scaled by its width relative to the widest filter of the mode, so that FIL1 appears widest and FIL3 narrowest. The name of the filter is written across the middle of its outline, and its width is shown when the pointer rests on it. The widths are taken from the manual of the radio [2]. In FM they are 15, 10 and 7 kHz, and selecting FIL2 or FIL3 also narrows the deviation of the transmitter. The widths of the SSB, CW, RTTY and AM filters are the defaults of the radio, which can be altered on the radio itself. Changes made with the knobs of the radio are reflected in the sliders at the next poll.

A row of small buttons beside the filter selector gives access to the remaining receiver functions, and each button is lit while its function is active. On the HF bands and 50 MHz the P.AMP button steps through the settings OFF, P.AMP1 and P.AMP2. P.AMP1 is a preamplifier of wide dynamic range, most effective on the lower HF bands, and P.AMP2 is a preamplifier of higher gain, most effective on the higher bands [2]. On 144 and 430 MHz the radio has a single preamplifier, and the button then switches it on and off and is labelled P.AMP. Its noise floor at 144 MHz has been measured as 11 dB lower with the preamplifier on [21], so that it is normally left on for weak signals such as APRS. The ATT button switches the 20 dB attenuator. The AGC button steps through the fast, mid and slow time constants, and its label shows the initial letter of the current setting. The NB and NR buttons switch the noise blanker and the noise reduction. These functions are read every two seconds, so changes made at the front panel of the radio are reflected within a few seconds.

The AN button switches the automatic notch, which removes steady tones such as carriers in SSB and AM, and the MN button switches the manual notch. The DSP button opens a panel with the remaining settings of the digital signal processor. The two Twin PBT controls, PBT1 and PBT2, move the edges of the passband of the intermediate-frequency filter. Moved together they shift the passband, and moved apart they narrow it. Each is shown as an offset from its centre position, and Centre returns both to the centre, where the filter has its full width and no shift. The button is labelled DSP* while the passband is shifted or narrowed. The panel also holds the position and width of the manual notch, with the widths WIDE, MID and NAR, and the levels of the noise reduction and the noise blanker. A value can be returned to the centre by tapping it twice. The settings are read when the panel is opened and every five seconds.

Receive incremental tuning is controlled from the row that holds the frequency display. The RIT button switches the offset into use, the minus and plus buttons change it in steps of 10 Hz, and the CLR button returns it to zero. The offset is shown in kilohertz with three decimal places, in the manner of the display of the radio, and is limited to 9.999 kHz either side of the operating frequency. Beside the mode selector, the DATA button selects the data variant of the current mode, such as USB-D, in which the transmit audio is taken from the source named by DATA MOD. That variant is required by most digital mode software.

Repeater operation is supported in the FM and DV modes, in which a further button appears beside the DATA button. Its label summarises the duplex setting, the offset in megahertz and, where a tone is in use, the CTCSS frequency, in the form DUP minus 0.600 T 91.5. Pressing the button opens a small panel in which simplex, DUP minus or DUP plus is chosen, the offset is selected from presets between 0.1 MHz and 7.6 MHz, and the tone is enabled either for transmission alone (TONE) or for transmission and squelch together (TSQL). The tone frequency is chosen from the 48 CTCSS tones accepted by the IC-705. With DUP minus selected the transmit frequency lies below the receive frequency by the amount of the offset, and with DUP plus it lies above the receive frequency by the same amount. The settings are read again whenever the panel is opened, on entry to FM or DV, and every three seconds while either mode remains in use. The CI-V commands concerned are listed in Table 1, and the offset and tone codes follow wfview [3].

### 7.5 Scope and waterfall

The scope controls are divided into two groups. The first group is applied to the radio and comprises the scope mode, the span, the reference level and the sweep speed. Four modes are provided. In centre mode the display is centred on the operating frequency and moves with it. In fixed mode the edges of the display remain fixed while the operating frequency moves across it. The two scroll modes are variants of these in which the display is scrolled as the edges are reached. The span can be set only in the centre modes.

The second group affects only the display in the application and comprises the floor, the contrast and the colour table described in Section 2.2. These settings are preserved between launches. The spectrum is 110 points high. Its vertical axis follows the logarithmic values of the radio, from the floor at the bottom to full scale at the top, and its grid lines are not labelled in decibels, since the number of decibels represented by one step of amplitude is not published by Icom. A frequency axis is drawn beneath the waterfall, with labels placed at round frequencies in steps of 1, 2 or 5 times a power of ten so that the labels are spaced at least 80 points apart. Faint grid lines are drawn at the same frequencies across the spectrum.

The row of scope settings can be hidden, and shown again, with the button marked by sliders in the connection bar, which is lit while the row is shown. Hiding it gives the waterfall about 50 to 100 points more height, which is most useful on an iPad held sideways, and the choice is remembered between launches. While the row is hidden, a small pause button is shown at the top right of the spectrum in place of the Pause button of the row.

The display can be frozen with the Pause button, or with the P key, so that a signal can be examined at leisure. While the display is paused, new sweeps from the radio are discarded and a badge marked PAUSED is shown, which resumes the display when it is tapped. The radio, the audio, the meters, the frequency display and tuning by tapping the waterfall continue to work normally. When the display is resumed, the waterfall is continued from the frozen image, and sweeps received during the pause are not shown.

### 7.6 Audio

Received audio is reproduced automatically once a connection has been made. A speaker button mutes the audio and a slider sets the volume. On the iPad an audio session is configured for simultaneous playback and recording so that transmission can begin without interruption of the received audio. Both audio paths are illustrated in Figure 15.

![Figure 15](figures/fig10-audio.png)

*Figure 15. Paths of received and transmitted audio.*

### 7.7 Transmission

Transmission is disabled when the application is first installed and must be enabled with the TX switch. Two modes of push-to-talk operation are offered. With the default setting the transmitter is keyed while the PTT button or the space bar is held. With the Latch option selected, one press keys the transmitter and a second press releases it. The PWR slider sets the RF output power, and the MIC slider sets the gain applied to the microphone signal. During transmission the output power, SWR and ALC meters are displayed in place of the S-meter, as on the display of the radio, and an SWR of 2 or more is shown in red. The transmitting state is also made evident in three further ways. The digits of the frequency are drawn in red, a red badge marked TX is shown beside the name of the radio, and a red frame is drawn round the whole window. The state shown is that reported by the radio, so these indicators also appear when the radio is keyed from its own microphone.

If the radio reports that it is receiving shortly after the application has keyed it, the transmitter is released and a message is displayed. That condition arises when the PTT command is refused or when the time-out timer of the radio has expired.

Microphone audio is captured by the audio engine of the host, converted to a single channel at 8 kHz, encoded as 16-bit PCM and sent to the radio in blocks of 20 ms. The audio engine delivers microphone samples in blocks of irregular size, often about 100 ms at a time, and each block passes through the main thread of the application, where it may be delayed by the drawing of the waterfall. The radio, on the other hand, plays transmit audio from a buffer of only 150 ms. If packets were sent as soon as each block arrived, they would reach the radio in bursts separated by gaps, the buffer of the radio would repeatedly run empty, and the transmitted speech would sound broken and rough. A reserve of 80 ms is therefore gathered before transmission of audio begins, and one packet is then sent every 20 ms by a timer on the network thread. The number of packets due is computed from the time elapsed since sending began, so that irregularity in the timer does not alter the rate. Audio older than 240 ms is discarded if a backlog develops, so that the delay cannot grow during a long transmission, and the reserve is gathered again if the supply runs out. The method follows the steady pacing used by wfview [3]. Because about 80 ms of audio is still held when the PTT button is released, the transmitter is kept keyed for a further 150 ms at the end of each transmission, so that the end of the last word is sent before the radio returns to receive. The display returns to receive at once. That delay applies only to a release by the operator, and the transmitter is released immediately whenever it is stopped by one of the safeguards described below.

The microphone gain set by the MIC slider is applied before a limiter, and a change to the slider takes effect immediately, even during a transmission. The limiter holds peaks at about 3 dB below full scale. Each peak is reduced at once and the gain recovers over about 150 ms, so that loud syllables are turned down smoothly rather than clipped, which would otherwise produce harsh distortion. A level bar beside the MIC slider shows the peak level of the audio being sent. It is green for normal speech, yellow when the level approaches the limit, and red while the limiter is acting, in which case the MIC setting should be reduced.

The quality of the transmitted audio also depends on settings of the radio. Audio received over the network is scaled by the WLAN MOD Level, found under SET, Connectors, MOD Input, and it is then processed by the speech compressor if COMP is enabled [2]. The MIC slider and the WLAN MOD Level should be adjusted together so that the ALC meter of the radio moves only slightly on voice peaks, since a transmitter driven well into ALC produces distorted and wide signals. A microphone or headset close to the mouth gives much better results than the built-in microphone of an iPad or Mac, which is distant from the speaker and receives the reverberation of the room. The result is best checked by transmitting into a dummy load while listening with the monitor function of the radio, or by recording the transmitted signal on a separate receiver.

The CW button opens the CW keyer. Text entered there is sent by the keyer of the radio with Send, or with Return, and Stop ends sending at once, discarding any text not yet passed to the radio. The radio accepts up to 30 characters in one command, so longer text is sent in several commands. The characters accepted are the letters, the digits, the space and ' ( ) + " , - / : = ? @, and others are omitted. A caret joins the two following letters into a prosign without the space between characters, as in ^AR. The six most recent texts are offered as buttons and are sent again with one tap. CW text is sent only while TX is switched on in the main window and in the CW or CW-R mode, and the radio keys the transmitter only while break-in is on or PTT is held. The panel also sets the keying speed, from 6 to 48 WPM, the pitch, from 300 to 900 Hz, and break-in, which is OFF, SEMI or FULL.

The AUDIO button opens the transmit audio settings of the radio. They are the speech compressor (COMP), with its level from 0 to 10, voice-operated transmission (VOX), with its gain, and the monitor (MONI), with its level, through which the transmitted signal can be heard. The button is lit while any of them is on.

The supply voltage (Vd) and the current drawn (Id) are shown under the name of the radio in the connection bar, and are read once a second, during reception as well as transmission, since the voltage of a battery falls under load. A voltage below 6.5 V is shown in red.

Several safeguards are applied, because a remote transmitter that remains keyed through a software or network fault could cause interference and could damage equipment. The transmitter is released automatically after 180 s. It is released whenever the application ceases to be the active application, since the release of a key cannot be detected reliably once focus has been lost. It is released when the connection fails and before any deliberate disconnection. The command that releases the transmitter is sent twice, so that the loss of a single packet does not leave the transmitter keyed. The safeguards apply to transmission keyed by the application. With VOX or break-in on, the radio keys itself, and those transmissions are not limited by the application. It remains the responsibility of the operator to confirm that remote operation is permitted under the terms of the relevant licence, and initial testing into a dummy load at low power is recommended. The transmit states and the conditions that end transmission are illustrated in Figure 16.

![Figure 16](figures/fig11-transmit.png)

*Figure 16. Transmit states and the conditions under which the transmitter is released.*

### 7.8 The keyboard map

Every command of the interface can be assigned to a key, with or without modifier keys. The assignments are edited in a sheet opened from the keyboard button in the connection bar. A command is selected and the new key is then pressed. A key assigned to one command is removed from any other command to which it was previously assigned, and the default assignments can be restored at any time. Keys are not intercepted while any text field is being edited, whether in the connection pop-up, on the Packet screen or among the messages, so that characters such as the full stop of an address reach the field. Each field reports its own focus for that purpose, since the pop-up has a focus scope separate from that of the main window. Letters are case-sensitive and are shown as they are typed, so that m and M are different keys, the capital being typed with the Shift key. The default assignments follow the conventions of the vi editor and are given in Table 10.

*Table 10. Default keyboard assignments.*

| Key | Command |
|---|---|
| l | Selected digit up |
| h | Selected digit down |
| k | Digit selector left, giving a coarser step |
| j | Digit selector right, giving a finer step |
| Up arrow | Next band up |
| Down arrow | Next band down |
| Right arrow | Wider span |
| Left arrow | Narrower span |
| m | Next mode |
| M | Previous mode |
| f | Next filter |
| r | RIT on or off |
| R | RIT offset cleared |
| Right bracket | RIT offset up by 10 Hz |
| Left bracket | RIT offset down by 10 Hz |
| g | Next AGC time constant |
| b | Noise blanker on or off |
| n | Noise reduction on or off |
| d | DATA mode on or off |
| u | Next duplex setting (simplex, DUP minus, DUP plus) |
| Full stop | Reference level up |
| Comma | Reference level down |
| c | Centre or fixed scope mode |
| p | Pause or resume the scope display |
| s | Mute or unmute audio |
| Shift up arrow | Volume up |
| Shift down arrow | Volume down |
| Space | Push to talk, held |
| Command k | Connect or disconnect |

The commands for tuning, RIT offset, reference level and volume are repeated while the key is held. The preamplifier, attenuator and repeater tone commands carry no default keys but can be assigned in the same way as any other command. The assignments are saved together with a list of the commands that existed at the time of saving. Commands added in later versions of the application therefore receive their default keys automatically, unless those keys have already been assigned elsewhere.

### 7.9 Packet radio and APRS

The Packet screen is opened with the button marked by radio waves in the connection bar. On the Mac it is opened in a window of its own, which can be moved and resized independently of the main window so that the spectrum and waterfall remain visible. On the iPad it is opened as a panel at the right of the main window, and it is closed with Done or with the same button. When Decode packet is switched on, the received audio is passed to the software TNC described in Section 5.6, and each frame heard is listed under Monitor in the customary form, with the source, destination and path followed by the information field. APRS reports are collected under Stations, where the latest position, the latest report and the number of packets are shown for each station, and the stations whose positions are known are marked on a map under Map. Objects and items are listed under their own names. Decoding continues while the screen is closed, and the setting is remembered between launches. Beside the counts of frames and stations, the number of received audio packets lost on the network or arriving too late since the connection was made is shown, in orange when it is not zero, so that a frame corrupted by a loss of audio can be distinguished from one corrupted by noise.

The main window and the Packet window are shown together in Figure 17, during reception of APRS traffic on 145.175 MHz.

![Figure 17](figures/fig16-packet-window.png)

*Figure 17. The main window and the Packet window on the Mac, with twelve frames from eight stations decoded, among them objects, digipeaters, a weather station and a handheld station, and no received audio lost.*

For APRS in Australia the radio is tuned to 145.175 MHz in FM. The squelch should be opened fully, since a squelch that opens only when a signal appears cuts off the start of each packet, and the flags at the start are needed by the receiver to lock to the bit timing.

The received audio can be recorded with Record audio, so that signals can be collected for testing and for the improvement of the decoder. Each recording is written as a 16-bit mono Waveform Audio File Format (WAV) file at the audio rate of the radio, and its name records the date, time, frequency and mode, as in WaveDeck-20261214-091500-145.175MHz-FM.wav. A recording ends when it is stopped, when the connection is closed or after one hour, and at 16 kHz it occupies about 2 MB per minute, or half as much at 8 kHz. Recordings are listed under Recordings, where each can be decoded again, shared or deleted. On the iPad they are also visible in the Files application, in the folder Recordings under On My iPad and WaveDeck. On the Mac a recording is shown in the Finder with the folder button beside it. The files are kept in the container of the application, in Library, Containers, the bundle identifier of the application, Data, Documents and Recordings within the home folder of the user, which can also be opened with Go to Folder in the Finder.

Position reports are sent from the Beacon view. The call sign of the station is entered, with a secondary station identifier (SSID) if one is wanted, together with a symbol, a comment and a digipeater path, which is WIDE1-1,WIDE2-1 by default. The position is taken from one of three sources chosen under Position from. Radio GPS takes the position from the GPS receiver of the IC-705, which is read with CI-V command 23 00 every ten seconds and used only if it was read within the last two minutes. The GPS of the radio must be switched on under GPS, GPS Set and GPS Select. This device takes the position from the location services of the iPad or Mac, for which permission is requested when it is first needed. With Fixed, a position is entered in decimal degrees, with south and west negative. The decoding of the position follows the layout given in the CI-V reference guide [1], which describes the hemisphere bytes and the order of the digits only for a position entered by hand. The same arrangement is assumed for the position read from the receiver, and a decoded position should be compared with the display of the radio before beacons are sent from it. Each report is sent as an uncompressed position without a timestamp, addressed to the destination APZWDK, the prefix APZ being reserved in APRS for experimental software. A beacon is sent once with Send beacon now, or repeatedly at an interval of between 30 s and one hour. Intervals shorter than 10 minutes are intended for testing, since on a shared APRS channel they take airtime from other stations, and a reminder to that effect is shown when one is chosen. Repeated beacons are switched off whenever the application is started. Packets are transmitted only while TX is switched on in the main window, the frequency and mode are not changed by the application, and a frame that has been sent is shown in the monitor with the mark sent. The deviation of the transmitted tones is governed by WLAN MOD Level on the radio and should be about 3 kHz.

APRS messages are exchanged in the Messages view, in which conversations are listed on the left and the selected conversation is shown on the right. A message addressed to the call sign entered in the Beacon view is placed in the conversation with its sender, and a count of unread messages is shown on the Packet button of the connection bar and on the Messages tab. A message that carries a number is acknowledged at once, as the protocol requires [16]. Since the sender repeats such a message until an acknowledgement is heard, each repeat is acknowledged again, in case the earlier acknowledgement was lost, but is not shown a second time. A message is written by choosing a conversation, or by entering a call sign for a new one, and is limited to 67 characters. Each outgoing message is given a number and is sent through the same queue as the beacons, and it is sent again after 30, 60, 120 and 240 s until an acknowledgement or a rejection is received. Its state is shown beneath it as sending, delivered, rejected or not acknowledged, and a message that was not acknowledged after five attempts can be sent again. Position beacons are sent with the data type that marks a station able to receive messages. Messages are kept between launches, but messages found in recordings are never acknowledged.

---

## 8. Testing and verification

The application has been tested with an IC-705 on an iPad running iPadOS and on a Mac running macOS, with the radio both joined to an existing wireless network and operated as an access point. Reception, the scope and waterfall, tuning, the receiver controls and transmission were exercised with the radio. Position beacons sent by WaveDeck on 14 December 2026 were received by the VK2AMW-3 digipeater, passed by an Internet gateway to the APRS Internet System and reported by aprs.fi, as shown in Figure 18, which confirms the transmitting half of the TNC on the air. The position of the first beacon was entered by hand for the test, and the map and the reported position have been omitted from the figure.

![Figure 18](figures/fig17-aprsfi-beacon.png)

*Figure 18. Report by aprs.fi of a beacon sent by WaveDeck from VK2APL-5, with the destination APZWDK and the path through VK2AMW-3.*

A unit test target, WaveDeckTests, is included and is run in Xcode with the Test command of the Product menu. No radio is needed. The tests examine the CI-V codec, including the encoding of frequencies, levels and scope settings and the decoding of replies. They examine the packet builders and parsers of the transport layer, using packets captured from a real IC-705 where possible, and they examine the encoding of passwords against known values. Further tests cover the snapping of frequencies to the tuning step, the stepping through lists of modes and settings, the conversion of meter readings, the choice of axis labels and the handling of key assignments. The pacing of transmit audio described in Section 7.7 is tested with a simulated clock, so that the reserve, the steady rate, the recovery from a delayed timer and the discarding of an old backlog are each checked without a radio, as is the conversion between samples and 16-bit PCM. The packet layer is tested with signals generated by its own modulator, to which twist and noise are added, and the frame check sequence, bit stuffing, AX.25 addresses and the decoding of each kind of APRS report are compared with values from the specifications [15], [16]. The reading and writing of WAV files are tested as well, as are the encoding of positions for transmission, the number of flags in the TX delay, the detection of a busy channel and the pacing of a clip without loss. The handling of messages is tested by simulating a conversation, in which acknowledgement, the suppression of repeats and the confirmation of delivery are checked. The commands for the receiver DSP, the CW keyer, the transmit audio settings, the supply meters, the VFOs and split, the memories, the band stacking registers and the GPS position are tested against the byte sequences of the CI-V reference guide [1]. The tests also check the decoding of memory contents, band stacking registers and positions, and the scales of keying speed, CW pitch and compressor level. Those features have so far been tested only in that way, and not yet with a radio.

The repair of frames is tested with frames in which one or two tones have been inverted and marked as the least reliable, which must be restored exactly, and with random tones and frames other than APRS frames, which must be rejected. The receiver of the software TNC is also tested on long recordings outside Xcode, with the programs and scripts kept in the folder aprs-tests and described in Section 5.6.4. Their copy of the receiver in C must be changed whenever the Swift receiver is changed, and its count of ten frames from the recording among the unit tests serves as a check that the two agree.

Two scripts allow the source to be checked without Xcode. The script app/scripts/check-brackets.py reports unbalanced brackets in any Swift file, and the script app/scripts/check-layers.sh reports any violation of the layer boundaries described in Section 5.1.

For diagnosis of connection problems, every packet other than keepalives and audio can be written to the console by setting the property logPackets of IcomNetworkLink.Settings to true. CI-V frames that are not recognised by the codec are ignored by the radio controller, and they can be studied in that packet log.

---

## 9. Troubleshooting

When the status text remains at the login stage, the most common causes are that Network Control is disabled on the radio, that another client is already connected, or that the user ID or password differs from that set in the radio. The radio may also ignore logins for a short time after a session has ended without a proper disconnection, as happens when the application is stopped from the debugger. The automatic retries described in Section 4.5 usually overcome that condition.

If the application runs on the Mac when the iPad was intended, the run destination in Xcode has been left at My Mac, and the iPad should be chosen instead, as described in Section 6.3. A message on the iPad that the developer is untrusted is cleared by approving the Apple account under Settings, General, VPN and Device Management, with the iPad connected to the internet, also as described in Section 6.3. An application that no longer opens after a week has reached the end of the period allowed by a free Apple account, and it is installed again from Xcode.

A report that the host is down or unreachable indicates either that the radio cannot be reached on the network or, on the Mac, that local network access has been refused to the application. The local network setting described in Section 6.5 should be checked first.

A report from another station that the transmitted audio is understandable but rough or broken indicates either overdrive or an irregular supply of audio. The ALC meter of the radio and the level bar beside the MIC slider should first be checked, as described in Section 7.7. Transmit statistics, comprising the packet rate, the peak level and the number of retransmission requests, are printed to the console once a second if the property logTransmitAudio of IcomNetworkLink is set to true. A steady rate of fifty packets per second with few retransmission requests indicates that the supply of audio is regular.

A connection that is made successfully but lost after a few seconds is characteristic of a weak wireless link. The radio should be placed closer to the access point, or the access point mode of the radio should be used and the host joined to it directly. The wireless interface of the IC-705 is known to have a short range and to be sensitive to interference [4]. Where an existing network is used, a channel width of 20 MHz should be selected on the access point, and one of the channels 1, 6 or 11 should be chosen in the 2.4 GHz band, since those channels do not overlap [4]. A large number of retransmission requests, interpreted as described in Section 4.4, indicates the same condition. The network software of the radio is also not free of faults, and a restart of the radio is sometimes found to clear a connection that cannot otherwise be established.

Messages in the Xcode console concerning the services linkd and AppIntents, a missing file named DetachedSignatures, or an unregistered factory are produced by the operating system and do not affect the application. Warnings that a picker selection is invalid may appear briefly at launch, before the radio has reported its settings, and are harmless. Repeated warnings that changes were published from within view updates indicate a defect of the kind described in Section 5.4 and should be reported together with a stack trace.

If the application stops responding, it can be paused from the debug bar in Xcode, and a stack trace of every thread can be printed by entering the command bt all at the debugger prompt. The trace shows whether the main thread is busy in the code of the application or is idle, in which case the fault lies elsewhere, most often in the network connection.

---

## 10. Limitations and further work

The network protocol has been reconstructed from open-source implementations rather than from a specification, and it may be altered by future firmware from Icom. The S-meter calibration is approximate, as discussed in Section 2.3. Audio is limited by default to a bandwidth of 4 kHz. The interface has been designed for the screen of an iPad or a Mac, and the iPhone is not supported. The VFOs, split operation, the memory channels, the band stacking registers, the CW keyer, the receiver DSP, the transmit audio settings, the supply meters and the reading of the GPS position were added after the tests with a radio and remain to be verified with one. Particular care is needed with the store to a memory channel and with the decoding of the GPS position, for the reasons given in Sections 7.3 and 7.9. Memory channels are read and recalled but cannot yet be named or cleared from the application, and the band stacking registers can be recalled but not written. The obfuscation of credentials described in Section 4.5 offers no protection against an observer on the same wireless network, and that weakness is inherent in the protocol rather than in the application. The National Marine Electronics Association (NMEA) data stream of the internal GPS receiver is not carried by the network protocol [4], so the position is read with CI-V command 23 00 instead, as described in Section 7.9.

Interfaces for other software, of the kind provided by kappanhang, could usefully be added in the Mac version. A rigctld server would allow logging and digital-mode programs such as WSJT-X to share control of the radio through Hamlib, and the received audio could be offered to such programs as an audio device. Support for the other radios listed in Section 1 is the most substantial extension in prospect. The network layer described in Section 4 is common to every Icom radio in which the RS-BA1 server is built, and it would be expected to serve those radios without change [3][4]. The CI-V layer is a different matter, and the differences that would have to be accommodated are summarised in Table 11. They would be gathered into one profile for each radio, held in the type RigProfile, and the profile would be chosen when the session is established, from the name and CI-V address that the radio reports in its capabilities packet.

*Table 11. Differences to be accommodated for each further radio.*

| Item | Difference from the IC-705 |
|---|---|
| CI-V address | A different default for each model, for example 98 for the IC-7610 and A2 for the IC-9700 in hexadecimal [3]. The address is also reported in the capabilities packet and could be read from there. |
| Menu commands | The commands of group 1A 05 address numbered menu items, and the numbering differs between models. The command used by the IC-705 to select WLAN audio would alter an unrelated setting on another radio, so such commands must be confined to the profile for which they were written. |
| Scope data | The number of points in each sweep differs, the IC-7610 and IC-7851 dividing each sweep into several parts. Radios with two receivers report the main and sub scopes separately, and the span presets and amplitude range differ. |
| Frequency field | Frequencies of 10 GHz and above on the IC-905 require a field of six bytes rather than five. |
| Bands, modes and levels | The bands, the modes, the steps of attenuator and preamplifier, the filters, the range of output power and the calibration of the meter all differ. |
| Dual receivers | The IC-7610, IC-7851 and IC-9700 have main and sub receivers. The commands used at present act on the selected receiver, and full support would require the variants of the commands that carry a receiver selector. |
| Server on a computer | A computer running the RS-BA1 server may report several radios in one capabilities packet, whereas a single radio is assumed at present. |
| Older models | The IC-7800 and IC-7700 may not provide scope data over CI-V, in which case control and audio alone would be offered. |

Each profile would be written from the CI-V reference guide of the radio concerned, with the rig files of wfview used only as a cross-check, since those files are distributed under the GNU General Public License. Each profile would finally have to be tested by an owner of the radio, with console logs supplied in the way that the support for the IC-705 was developed. The IC-7610 and the IC-9700 would be the natural first candidates, being common and well documented. A comparison of those two radios with the IC-705, prepared in advance of that work, is given in Appendix A.

The software TNC now receives and transmits, and position beacons and messages are sent. Bulletins and messages to groups are not yet handled. A gateway to the APRS Internet Service (APRS-IS) network, smart beaconing that adapts the interval to speed and course, and a server for the KISS host protocol of TNCs through which other devices could use the iPad and radio as a TNC remain to be added.

---

## 11. Development of the software

The application, its unit tests, the README, this manual, its figures and the accompanying presentation were written by Claude, the artificial intelligence (AI) model developed by Anthropic, working as Claude Opus 5.5 at the direction of the author. The author set the requirements and chose among the options that were proposed. The author also built every version in Xcode, tested it on an IC-705, and returned the console logs, stack traces and screenshots from which faults were diagnosed. The wfview source and the presentation template were likewise supplied by the author. Claude had no Swift compiler and no access to the radio, so its own checks were confined to Python models of the arithmetic, the scripts described in Section 8, and comparison with the open-source implementations [3][4]. Every build and every test on the air was therefore carried out by the author.

The work took place on a single day, 13 December 2026, from the first request at about 3 pm to the first contact (QSO) made with the application on an iPad at about 10.30 pm, Sydney time. The first request was followed by research and by the structure of the application, and the login and connection faults found on the radio had been removed by about 4 pm. Tuning, the band selector and the scope controls followed, and transmission was working by about 7.35 pm, after an investigation that showed the fault to lie partly in a setting of the radio. The receiver functions, duplex operation, access point mode and the documentation were added in the evening, and the first QSO followed. The elapsed time of about seven and a half hours includes the building and testing carried out by the author and the intervals between requests, and so it overstates the time spent writing the code.

Questions, corrections and reports of faults may be sent to Philip VK2APL at philip.vk2apl@gmail.com.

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

[11] Icom America Inc., *Connecting the IC-705 to the RS-BA1 Software Using WiFi*, Knowledge Base article. Icom America, 2021. Available from icomamericasupport.zendesk.com.

[12] Icom Inc., *RS-BA1 Version 2 Preparations*, IP remote control software. Osaka, Japan, Icom Inc., 2023.

[13] Icom Inc., *IC-7760 HF/50 MHz Transceiver*, product brochure. Osaka, Japan, Icom Inc., 2024.

[14] Icom Inc., *IC-905 Basic Manual*, VHF/UHF/SHF all mode transceiver. Osaka, Japan, Icom Inc., 2023.

[15] W. A. Beech, D. T. Nielsen and J. Taylor, *AX.25 Link Access Protocol for Amateur Packet Radio*, version 2.2. Tucson, Arizona, Tucson Amateur Packet Radio Corporation, 1998.

[16] APRS Working Group, *APRS Protocol Reference*, version 1.0.1, ed. I. Wade. Tucson, Arizona, Tucson Amateur Packet Radio Corporation, 2000.

[17] Icom Inc., *IC-9700 CI-V Reference Guide*, VHF/UHF all mode transceiver. Osaka, Japan, Icom Inc. Available from the Icom support website.

[18] Icom Inc., *IC-7610 CI-V Reference Guide*, HF/50 MHz transceiver. Osaka, Japan, Icom Inc. Available from the Icom support website.

[19] J. Langner, WB2OSZ, *A Better APRS Packet Demodulator, Part 1, 1200 Baud*. Dire Wolf documentation, 2017. Available from the Dire Wolf repository on GitHub.

[20] J. Langner, WB2OSZ, *Dire Wolf, a Software Terminal Node Controller*. Source repository github.com/wb2osz/direwolf, GNU General Public License, version 2.

[21] American Radio Relay League, "Icom IC-705 HF/VHF/UHF All-Mode Portable Transceiver," Product Review, *QST*, February 2021. Newington, Connecticut, ARRL.

[22] WA8LMF, *TNC Test CD*, version 1.1. Recordings of APRS traffic for the testing of terminal node controllers, wa8lmf.net/TNCtest.

---

## Appendix A. Profiles for the IC-9700 and the IC-7610

Only the IC-705 has been tested. The appendix records a survey of what profiles for the IC-9700 and the IC-7610 would require, together with the preparations made so far and a profile for the IC-9700 that awaits a test with a radio. The profile is chosen at login. A first choice is made from the name that the radio reports and, failing that, from its CI-V address. The transceiver ID is then read with the command 19 00, which returns the identifier of the model whatever names or addresses the owner has set, and the choice is confirmed or corrected by it. The model so identified is shown at the right of the connection bar, with the name of the radio beneath it where the owner has changed that name. A radio for which no profile exists is operated with the profile of the IC-705, and a warning is shown in the same place. The menu items that select the source of transmit audio, the names of their values and the value that selects audio from the network are now held in the profile rather than in the code, as are the bands, the widths of the filters and the number of preamplifiers on each band. A profile for another radio therefore consists largely of values taken from its CI-V reference guide.

### A.1 Sources

The CI-V commands of both radios are published by Icom in a reference guide for each model [17][18], in the same form as the guide for the IC-705 [1]. The network protocol is common to all three radios [3][4]. kappanhang lists the IC-9700, the IC-7610 and the IC-785x as compatible, but the only setting in it that is particular to a radio is the CI-V address, which is given on the command line. The commands it sends are taken from the IC-705 guide, its band table is that of the IC-705, and its audio is fixed at 48 kHz [4]. It therefore confirms that the network protocol is shared, while offering nothing about the differences in the command set. wfview, by contrast, holds a definition file for each radio in which the address, the number of receivers, the geometry of the scope data, the bands, the modes, the audio inputs and every command are recorded [3]. The comparison in Table A1 was made from the files for the IC-705, the IC-9700 and the IC-7610. Since wfview is distributed under the GNU General Public License, the values are to be taken from the Icom guides when a profile is written, and wfview is to serve only as a cross-check, as was done for the IC-705.

*Table A1. Comparison of the IC-705 with the IC-9700 and the IC-7610, from the definition files of wfview [3].*

| Item | IC-705 | IC-9700 | IC-7610 |
|---|---|---|---|
| CI-V address (hexadecimal) | A4 | A2 | 98 |
| Receivers and VFOs | 1 and 2 | 2 and 2 | 2 and 1 |
| Network connection | Wi-Fi | Ethernet | Ethernet |
| Scope sequences, amplitude limit and points | 11, 160 and 475 | 11, 160 and 475 | 15, 200 and 689 |
| Receiver selector prefix 29 | Not used | Not used | Used by about 25 commands |
| Commands 25 and 26 for either VFO | Present | Present | Absent |
| AGC command | 16 12 | 16 12 | 1A 04 |
| LAN MOD level (1A 05 item) | 0117 | 0114 | 0090 |
| DATA OFF MOD (1A 05 item) | 0118 | 0115 | 0091 |
| DATA1 MOD (1A 05 item) | 0119 | 0116 | 0092 |
| Value selecting network audio | WLAN, 3 | LAN, 5 | LAN, 5 |
| Bands | HF, 6 m, 2 m, 70 cm, air and WFM | 2 m, 70 cm and 23 cm | HF and 6 m, with 60 m, 630 m and 2200 m |
| Modes beyond those of the IC-705 | None | DD | PSK and PSK-R, without DV and WFM |
| Status in WaveDeck | Supported and tested | Profile written, not yet tested | Not yet implemented |

### A.2 The IC-9700

The IC-9700 is close to the IC-705 in its command set. The commands used by WaveDeck for frequency, mode, filters, levels, functions, meters, scope data and transmission are the same, and the commands 25 and 26 that reach either VFO are present. The differences lie in the CI-V address, in the menu items of group 1A 05, whose numbers are lower than those of the IC-705 by three for the items concerned with transmit audio, and in the value 5 by which the LAN input is selected. The bands are 2 m, 70 cm and 23 cm, the DD data mode is added, and the preamplifier setting distinguishes internal and external preamplifiers. Satellite operation and the selection of main and sub bands are provided by the radio as well, but they could be left aside in a first profile. A profile for the IC-9700 therefore consists largely of the address, the menu numbers, the input value and a band list, and such a profile has been written from the reference guide [17]. In it the CI-V address is A2, the items 0115 and 0116 select the source of transmit audio in the voice and data modes, the value 5 selects the LAN input, and the attenuator gives 10 dB. The bands are 2 m, 70 cm and 23 cm, and DD is added to the modes. The power meter of the IC-9700 reports a percentage of the maximum power of the band, and the reading is converted to watts with the maximum of the band in use, which is 100 W on 2 m, 75 W on 70 cm and 10 W on 23 cm. The internal preamplifier is switched by WaveDeck, whereas an external preamplifier is left as it has been set on the radio and is shown as EXT. The IC-9700 transmits only on its main band, and the commands 25 and 26 reach only that band. For that reason the main band and the scope of the main band are selected at login with the commands 07 D0 and 27 12 00, the selection is read with the command 07 D2 at every second poll, and a button that selects the main band again is shown at the right of the connection bar whenever the sub band has been chosen on the radio. Satellite mode, in which the radio refuses the commands 25 and 26, is read with the command 16 5A and reported in the same place. The widths of the filters follow those of the IC-705, since the guide does not list them. The profile is to be regarded as untested until it has been used with a radio.

### A.3 The IC-7610

The IC-7610 requires changes to the radio layer itself. About 25 commands concerned with the receiver, among them the AF and RF gains, squelch, noise reduction, noise blanker, passband tuning, preamplifier, attenuator, filter width, S-meter and tones, may be preceded by the prefix 29 and a byte that selects the main or the sub receiver. The commands 25 and 26 are not listed for the radio, so that frequency and mode would be handled through the older commands 05 and 06 together with the command that reports the receive frequency. The time constant of the AGC is set by 1A 04 rather than by 16 12. The items of group 1A 05 concerned with transmit audio lie between 0089 and 0092, and further inputs for DATA2 and DATA3 are provided. The scope data are sent in up to 15 sequences of up to 689 points with amplitudes up to 200, whereas the present decoder assumes the 11 sequences, 475 points and amplitude limit of 160 of the IC-705. The radio covers only the HF bands and 6 m, its modes include PSK and omit DV and WFM, and the repeater panel described in Section 7.4 would therefore not be offered. A selector for the main and sub receivers would also be needed in the interface.

### A.4 The network layer

No change to the network protocol is expected. The capabilities record sent by each radio indicates whether it is to be identified by its GUID or by its MAC address, a distinction that WaveDeck already observes, and it also lists the audio sample rates that the radio supports [3]. The model name is carried in plain text in the connection information packet [4], so that the profile could be chosen automatically at login. The rates could likewise be read from the capabilities record rather than assumed.

### A.5 Work required

The work for each radio would proceed in four stages. The model name and CI-V address would first be read at login and used to select a profile. The values of Table A1 would then be checked against the Icom guide for the radio and entered in the profile. For the IC-7610 the receiver prefix, the alternative frequency and mode commands and a scope decoder of variable size would next be added to the radio layer. Each profile would finally be tested by an owner of the radio, with console logs, before being declared supported.

