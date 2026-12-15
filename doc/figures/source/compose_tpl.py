"""Fill the template-derived base deck: title, section breaks, figure slides, interface tour, notes.

Then run aprs_slides.py on the result, which adds and updates the APRS decoder slides."""
import re
import copy, json, sys
from pptx import Presentation
from pptx.oxml.ns import qn
from pptx.oxml import parse_xml
from pptx.util import Inches, Pt, Emu
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from PIL import Image

BASE, FIGS, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
prs = Presentation(BASE)
figs = Presentation(FIGS)
OCHRE = RGBColor(0xE6, 0x46, 0x26)
REPO_URL = "https://github.com/phwl/wavedeck"
P = "{http://schemas.openxmlformats.org/presentationml/2006/main}"
A = "{http://schemas.openxmlformats.org/drawingml/2006/main}"


from lxml import etree
ARROW_END = etree.fromstring('<a:tailEnd xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" type="triangle" w="med" len="med"/>')


def set_text(shape, text):
    """Replace a text box's text, keeping the formatting of its first run."""
    tf = shape.text_frame
    paras = tf.paragraphs
    first = paras[0]
    runs = first.runs
    for p in paras[1:]:
        p._p.getparent().remove(p._p)
    if runs:
        runs[0].text = text
        for r in runs[1:]:
            r._r.getparent().remove(r._r)
    else:
        first.text = text


def set_notes(slide, text):
    tf = slide.notes_slide.notes_text_frame
    tf.text = text


def next_id(slide):
    ids = [int(e.get("id")) for e in slide.shapes._spTree.iter() if e.tag.endswith("}cNvPr")]
    return max(ids + [1]) + 1


def transplant(fig_index, slide):
    """Copy the figure shapes from the figure deck into the slide (same coordinates)."""
    src = figs.slides[fig_index].shapes._spTree
    dst = slide.shapes._spTree
    nid = next_id(slide)
    for el in list(src):
        if el.tag in (P + "sp", P + "cxnSp", P + "grpSp", P + "pic"):
            new = copy.deepcopy(el)
            for c in new.iter():
                if c.tag.endswith("}cNvPr"):
                    c.set("id", str(nid)); nid += 1
            dst.append(new)


def prepare_content(slide, tag, title, lead):
    keep = {"Top bar", "Section tag", "Title", "Lead"}
    for sh in list(slide.shapes):
        if sh.name not in keep:
            sh._element.getparent().remove(sh._element)
    for sh in slide.shapes:
        if sh.name == "Section tag": set_text(sh, tag)
        elif sh.name == "Title": set_text(sh, title)
        elif sh.name == "Lead": set_text(sh, lead)


def textbox(slide, x, y, w, h, text, size=10, bold=False, color=RGBColor(0, 0, 0), align=PP_ALIGN.LEFT, name=None):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    if name: tb.name = name
    tf = tb.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = Emu(36576)
    tf.margin_top = tf.margin_bottom = Emu(18288)
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    p = tf.paragraphs[0]
    p.alignment = align
    r = p.add_run(); r.text = text
    r.font.size = Pt(size); r.font.bold = bold; r.font.name = "Arial"; r.font.color.rgb = color
    return tb


def marker(slide, cx, cy, d, n, name):
    s = slide.shapes.add_shape(MSO_SHAPE.OVAL, Inches(cx - d / 2), Inches(cy - d / 2), Inches(d), Inches(d))
    s.shadow.inherit = False
    s.name = name
    s.fill.solid(); s.fill.fore_color.rgb = OCHRE
    s.line.color.rgb = RGBColor(0xFF, 0xFF, 0xFF); s.line.width = Pt(0.75)
    tf = s.text_frame
    tf.margin_left = tf.margin_right = 0; tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    tf.word_wrap = False                        # two digits stay on one line in a small marker
    p = tf.paragraphs[0]; p.alignment = PP_ALIGN.CENTER
    r = p.add_run(); r.text = str(n)
    small = d < 0.18
    r.font.size = Pt((8 if n < 10 else 6.5) if small else (9 if n < 10 else 8)); r.font.bold = True; r.font.name = "Arial"
    r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)


slides = list(prs.slides)

# No school names or university logo: drop the logo from the layout the slides use.
for layout in prs.slide_layouts:
    if layout.name == "Title Slide":
        for sh in list(layout.shapes):
            if sh.name == "Freeform 5":
                sh._element.getparent().remove(sh._element)

# ---- Title slide: text, and the app screenshot in place of the template picture
t = slides[0]
for sh in list(t.shapes):
    if sh.name == "TextBox 2":          # school names
        sh._element.getparent().remove(sh._element)
    elif sh.name == "TextBox 3":
        set_text(sh, "WaveDeck: Wi-Fi Control and Waterfall Display for the Icom IC-705")
    elif sh.name == "TextBox 4":
        set_text(sh, "December 2026")
    elif sh.name == "TextBox 6":
        tf = sh.text_frame
        tf.text = ""
        p1 = tf.paragraphs[0]
        r = p1.add_run(); r.text = "Philip VK2APL"
        r.font.size = Pt(12); r.font.name = "Arial"; r.font.bold = True; r.font.color.rgb = RGBColor(0x41, 0x41, 0x41)
        r = p1.add_run(); r.text = "   "
        r.font.size = Pt(12); r.font.name = "Arial"
        r = p1.add_run(); r.text = "philip.vk2apl@gmail.com"
        r.font.size = Pt(12); r.font.name = "Arial"; r.font.color.rgb = OCHRE
        r.hyperlink.address = "mailto:philip.vk2apl@gmail.com"
        p3 = tf.add_paragraph(); p3.space_before = Pt(4)
        r = p3.add_run(); r.text = "github.com/phwl/wavedeck"
        r.font.size = Pt(12); r.font.name = "Arial"; r.font.color.rgb = OCHRE
        r.hyperlink.address = REPO_URL
    elif sh.shape_type == 13:  # the template photograph
        x, y, w, h = sh.left, sh.top, sh.width, sh.height
        sh._element.getparent().remove(sh._element)
# Screenshot in a window frame with a shadow, on the right-hand side.
def add_shadow(shape):
    spPr = shape._element.spPr
    for old in spPr.findall(qn("a:effectLst")):
        spPr.remove(old)
    spPr.append(parse_xml(
        '<a:effectLst xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<a:outerShdw blurRad="190500" dist="76200" dir="5400000" algn="t" rotWithShape="0">'
        '<a:srgbClr val="000000"><a:alpha val="40000"/></a:srgbClr></a:outerShdw></a:effectLst>'))

img = Image.open("ui.png")
crop_w, crop_h = 1.0, 1.0                      # the whole window
win_w, bar_h = 4.3, 0.24
pic_h = win_w * (img.height * crop_h) / (img.width * crop_w)
win_x, win_y = 5.4, (5.625 - bar_h - pic_h) / 2
frame = t.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(win_x), Inches(win_y),
                           Inches(win_w), Inches(bar_h + pic_h + 0.03))
frame.name = "Window frame"; frame.adjustments[0] = 0.03
frame.fill.solid(); frame.fill.fore_color.rgb = RGBColor(0x2B, 0x2B, 0x2B); frame.line.fill.background()
add_shadow(frame)
for k, colour in enumerate([(0xFF, 0x5F, 0x57), (0xFE, 0xBC, 0x2E), (0x28, 0xC8, 0x40)]):
    dot = t.shapes.add_shape(MSO_SHAPE.OVAL, Inches(win_x + 0.12 + k * 0.15), Inches(win_y + 0.075),
                             Inches(0.09), Inches(0.09))
    dot.name = f"Window button {k + 1}"; dot.shadow.inherit = False
    dot.fill.solid(); dot.fill.fore_color.rgb = RGBColor(*colour); dot.line.fill.background()
title = textbox(t, win_x + 1.0, win_y, win_w - 2.0, bar_h, "WaveDeck", size=9,
                color=RGBColor(0xBF, 0xBF, 0xBF), align=PP_ALIGN.CENTER, name="Window title")
pic = t.shapes.add_picture("ui.png", Inches(win_x), Inches(win_y + bar_h), Inches(win_w), Inches(pic_h))
pic.name = "App screenshot"
t._element.set("showMasterSp", "0")             # no slide number on the title slide
band = t.shapes.add_shape(MSO_SHAPE.RECTANGLE, 0, 0, prs.slide_width, Inches(0.3))
band.name = "Top band"; band.shadow.inherit = False
band.fill.solid(); band.fill.fore_color.rgb = OCHRE; band.line.fill.background()
pic.crop_right = 1 - crop_w
pic.crop_bottom = 1 - crop_h
set_notes(t, "This presentation describes WaveDeck, an application for the iPad and the Mac that provides Wi-Fi control "
             "and a waterfall display for the Icom IC-705. It covers the RS-BA1 protocol through which the radio is reached, "
             "the organisation of the software, and the installation of the application from GitHub. The picture shows "
             "the main window of the application on the Mac. Questions and reports of faults may be sent to Philip VK2APL "
             "at philip.vk2apl@gmail.com.")

# ---- Section breaks
breaks = {1: ("Introduction", "This section introduces the application and its main window."),
          4: ("Protocol", "This section describes the two protocols through which the radio is reached, namely Icom's RS-BA1 "
                          "protocol over UDP and the CI-V command protocol carried within it."),
          12: ("Software", "This section describes the organisation of the software and the paths taken by commands and audio."),
          18: ("Installation", "This section describes the organisation of the repository, the installation of the application and the settings required on the radio."),
          22: ("Development", "This section records how the application was developed and the time that the work required.")}
for i, (name, note) in breaks.items():
    s = slides[i]
    for sh in s.placeholders:
        if sh.placeholder_format.idx == 18:
            sh.text_frame.text = name
    set_notes(s, note)

# ---- Content slides: (slide index, figure index or None, tag, title, lead, notes)
content = [
 (2, 0, "Introduction", "System Overview",
  "The RS-BA1 protocol runs three UDP streams over Wi-Fi between IcomNetworkLink and the radio.",
  "WaveDeck controls an Icom IC-705 over its wireless network interface and displays the band scope as a spectrum and a "
  "waterfall. The radio contains a server for Icom's RS-BA1 remote control protocol, and the class IcomNetworkLink in the Transport layer of the "
  "application communicates with that server over three UDP streams. The control stream carries the login and the negotiation of the other streams, the "
  "CI-V stream carries commands, replies and scope data, and the audio stream carries received and transmitted audio. The "
  "radio may either join an existing network or act as an access point itself, in which case its address is fixed at "
  "192.168.59.1."),
 (3, None, "Introduction", "The Main Window",
  "All controls are placed in one window, with the radio settings above the scope.",
  "The main window is shown as it appears on the Mac during reception on the two-metre band, and the numbered regions follow "
  "the window from top to bottom. The connection bar begins with a button labelled Disconnected in red or Connected in "
  "green, which is pressed to connect or disconnect and whose arrow opens the address, user identifier and password of the radio, "
  "followed by the buttons that open the keyboard map and the Packet window. The "
  "frequency is displayed in the Icom manner, the marker above the digits indicating the tuning step, and it is followed by "
  "the RIT control, the repeater settings, the DATA switch and the mode buttons. The receiver rows contain the S-meter, the "
  "gain controls, the filters and the receiver functions, and the transmit row contains the PTT button, the power and microphone "
  "levels and the transmit meters. The lower half is occupied by the scope controls, the spectrum and the waterfall, in which "
  "the red line marks the tuned frequency. In the example, a two-metre repeater near 146.8 MHz is received, with a negative "
  "offset of 600 kHz set for transmission, the narrowest FM filter selected and the scope spanning 1 MHz. A short "
  "transmission on the repeater appears in the waterfall at the red line. In a narrower window the mode buttons "
  "are replaced by a menu, as here."),
 (5, 1, "Protocol", "Protocol Stack",
  "CI-V frames are carried by the RS-BA1 protocol over UDP, and colours mark the WaveDeck layers.",
  "The IC-705 is commanded through CI-V, a byte-oriented protocol that Icom documents for each radio. Over a network, CI-V "
  "frames are not sent as bare datagrams but are carried by the RS-BA1 protocol, which also provides authentication, "
  "sequence numbering, keepalive and audio. The RS-BA1 protocol has not been published by Icom, and its structure is known "
  "from two open-source clients, kappanhang and wfview, on both of which the implementation in WaveDeck draws. "
  "The colours show where each part is handled. The CI-V frames are built and read by the CI-V codec layer, in CIVCodec. "
  "The login, the stream set-up and the RS-BA1 header with its sequence numbers, pings and retransmission are handled by "
  "the Transport layer, in IcomNetworkLink, which runs one IcomUDPStream for each of the three streams. The audio samples "
  "are passed through the Transport layer to the GUI layer, where AudioPlayer and MicrophoneCapture play and record them. "
  "UDP, IP and Wi-Fi are the standard internet protocols, implemented by the operating system rather than by WaveDeck, which reaches them through NWConnection in Apple's Network framework. The same colours are used for these "
  "layers on the other slides, including the three streams of the system overview."),
 (6, 2, "Protocol", "RS-BA1 Connection Sequence",
  "Each stream is opened with a handshake, after which the login is carried by the control stream.",
  "Each of the three streams is established by the same short exchange of probe and readiness packets, after which the "
  "control stream carries the login and the negotiation of the other two streams. The hexadecimal numbers on the arrows "
  "identify the packets, but they are of two different kinds. The values 03, 04 and 06 on the first four lines are packet "
  "types, read from the type field of the common header described on the next slide. These handshake packets consist of "
  "the header alone, so the type is all that distinguishes them. The values written with the prefix 0x are packet lengths "
  "in bytes. Thus 0x80 is the 128-byte login packet, 0x60 its 96-byte reply, 0x40 the 64-byte token packet, 0xA8 the "
  "168-byte capabilities packet for a single radio, 0x90 the 144-byte connection information packet and 0x50 the 80-byte "
  "status packet. All of these carry the same type, 00 for data, so the type cannot tell them apart, and both wfview and "
  "WaveDeck recognise them by their length instead. The last line carries no number because it represents the whole "
  "handshake repeated on the CI-V and audio ports rather than a single packet. The pings, idle packets and retransmission "
  "requests that run alongside throughout the session are omitted for clarity. In the login, the user identifier and "
  "password are sent in an obfuscated form, and the radio replies with a token that is renewed every minute. The status "
  "reply gives the ports of the CI-V and audio streams, which are then opened in the same way."),
 (7, 3, "Protocol", "RS-BA1 Packet Header",
  "Every UDP datagram carries a 16-byte RS-BA1 header followed by a login, CI-V or audio payload.",
  "The slide opens up one packet of the protocol stack on the previous slides, using the same colours. The grey bar is the "
  "UDP datagram, sent on the port of one of the three streams. At the start of the datagram the Transport layer, in "
  "IcomUDPStream, places the sixteen-byte RS-BA1 header, shown in navy, which holds the total length, the packet type, a "
  "sequence number and the identifiers of the sending and receiving streams. All of its fields are little-endian. After the "
  "header comes the payload, whose kind depends on the stream. On the control stream it is the login, token or stream "
  "set-up, which the Transport layer also handles. On the CI-V stream it is a CI-V frame, which is passed up to the CI-V "
  "codec layer, and on the audio stream it is a block of PCM samples, which is passed to the GUI layer for playback. "
  "The seven values of the type field are listed below. The handshake packets and a single retransmission request consist "
  "of the header alone, and a ping adds a few bytes to make 0x15 in all. Data packets all carry type 00 and are "
  "distinguished by their length, so that 0x80 is the login and 0x60 its reply, a property on which the implementation "
  "relies throughout."),
 (8, 4, "Protocol", "RS-BA1 Keepalive and Loss Recovery",
  "Lost packets are detected from gaps in the RS-BA1 sequence numbers and are requested again.",
  "Since UDP gives no guarantee of delivery, the RS-BA1 protocol detects lost packets from gaps in the sequence numbers. In the "
  "example, packet 43 fails to arrive, the gap is noticed when packet 44 is received, and a retransmission request of type 01 "
  "is sent, after which the radio repeats the packet. Requests are repeated every 0.1 s and abandoned after four attempts. "
  "Pings are exchanged every half second, an idle packet is sent whenever nothing else has been sent for 0.1 s, and a stream "
  "that falls silent for ten seconds is treated as lost. A steady trickle of retransmission requests is normal on Wi-Fi and "
  "has no audible effect, since the packets are recovered. Only packets for which every request fails are truly lost, and "
  "those are heard as gaps in the audio. The kappanhang client uses this distinction to judge the quality of a link."),
 (9, 5, "Protocol", "CI-V Frames",
  "Commands and replies are written in Icom's CI-V format, with numbers held in binary coded decimal.",
  "A CI-V frame begins with two FE bytes and ends with FD. Between them are the address of the receiving device, the address "
  "of the sender, a command, an optional subcommand and the data. Numbers are sent in binary coded decimal, so that the "
  "frequency 14.074 000 MHz becomes the five bytes 00 40 07 14 00, the least significant pair of digits being sent first. The "
  "radio acknowledges a setting with FB or refuses it with FA, and changes made at its front panel are announced unprompted "
  "to the broadcast address."),
 (11, 6, "Protocol", "Scope Data",
  "Scope sweeps arrive as CI-V frames on the CI-V stream and are passed up through the layers.",
  "The scope data are an example of the CI-V frames shown in orange in the protocol stack. The spectrum is computed inside "
  "the radio, which sends each finished sweep as CI-V frames with command 27 00 on the CI-V stream. IcomNetworkLink, in the "
  "Transport layer, removes the RS-BA1 header and passes the frames up, CIVCodec, in the CI-V codec layer, decodes them, "
  "and ScopeAssembler, in the Radio control layer, assembles each sweep of 475 points, each an amplitude between 0 and 160. "
  "Over the network each sweep arrives as a single part. WaterfallRenderer, in the GUI layer, then maps amplitude to colour "
  "according to the floor and contrast settings and the selected palette. Each box is coloured by its layer, as in the "
  "protocol stack and the software layers. A steady carrier appears in the waterfall as a vertical line and a voice signal "
  "as a ragged band. The colour index of each point is (a minus floor times A) times (N minus 1), divided by range times A, "
  "where A is the amplitude limit and N the number of colours. The Pause control freezes the display without interrupting "
  "the radio. The scope is controlled through group 27 of the CI-V commands. Command 27 00 carries the sweep data from the "
  "radio, 27 10 turns the scope on or off, 27 11 asks the radio to send sweeps over CI-V, 27 14 selects centre or fixed "
  "mode, 27 15 sets the span, 27 19 the reference level and 27 1A the sweep speed. All except 27 00 are sent by WaveDeck."),
 (14, 7, "Software", "Software Layers",
  "Four layers are stacked, each built only on the one below, and a Packet layer is placed beside them.",
  "The software is divided into four stacked layers. The Transport layer implements the RS-BA1 protocol in IcomNetworkLink, "
  "the CI-V codec layer translates between commands and CI-V bytes, the radio-control layer keeps the model of the state of "
  "the radio and schedules commands, and the graphical layer presents that state. Each depends only on the layer immediately "
  "beneath it. A fifth layer, Packet, holds the software TNC and APRS. It is placed beside the stack rather than in it, "
  "because it works on audio samples and frames alone and uses no other layer. Only the GUI uses it, through PacketModel, "
  "which passes it the received audio and receives decoded frames, and which takes the AFSK audio it produces for "
  "transmission. A script in the repository checks all of these rules. A different link, such as Bluetooth, or a different "
  "Icom radio could therefore be supported by changes confined to a single layer."),
 (15, 8, "Software", "Path of a Command",
  "A tuning step is passed down through the layers to the radio, and the reply is returned the same way.",
  "The path of a single tuning step is traced from the key press to the radio and back. The new frequency is displayed at "
  "once, and the command is placed on a queue that keeps only one command in flight, so that the radio is not overrun. The "
  "codec turns the command into a CI-V frame, which IcomNetworkLink sends on the CI-V stream. Replies and unprompted reports "
  "return through the frame parser and the codec to the state model, from which the display is redrawn. Frequency reports "
  "that arrive within 0.8 s of a change made by the application are disregarded, so that holding a key steps the frequency "
  "evenly."),
 (16, 9, "Software", "Audio Paths",
  "Audio is received as 16-bit PCM at 16 kHz and sent at 8 kHz.",
  "Received audio is requested as 16-bit linear PCM at 16 kHz by default, which improves the sound and the decoding of packets, "
  "or at 8 kHz, which halves the Wi-Fi traffic and is sufficient for speech and for Morse. A jitter buffer of "
  "0.15 s absorbs the variation in arrival times over Wi-Fi, and any backlog beyond 0.5 s is discarded so that the audio "
  "remains close to real time. Received packets are first put back in sequence order, and a packet lost on Wi-Fi is "
  "replaced by silence of the same length, so that the timing needed by the packet decoder is kept. For transmission, the microphone signal is converted to 16-bit PCM at 8 kHz, since the transmitter passes less than 3 kHz, and its peaks are "
  "held below full scale by a limiter rather than clipped. The microphone delivers audio in irregular blocks, often 100 ms "
  "at a time, whereas the radio plays from a buffer of only 150 ms, so packets are not sent as they arrive. A reserve of "
  "80 ms is gathered first, and one packet of 20 ms is then sent at a steady pace, as wfview also does. Without that "
  "pacing the radio's buffer runs empty between bursts and the transmitted speech sounds broken. The radio uses this audio only when its MOD input settings, DATA OFF MOD and DATA MOD, are set to WLAN."),
 (17, 10, "Software", "Transmit Safeguards",
  "Transmission is disabled by default and is released under several conditions.",
  "Transmission remains disabled until the TX switch is enabled, and microphone access is requested at the first use. The "
  "transmitter is keyed with the CI-V command 1C 00 01 and released with 1C 00 00, which is sent twice in case one copy is "
  "lost. The transmitter is also released after 180 s, when the application ceases to be active, when the connection fails, "
  "and when the radio refuses the command or reports that it has returned to receive. While the radio is transmitting, the "
  "window frame, the frequency digits and a TX badge are shown in red."),
 (20, 11, "Installation", "Installation from GitHub",
  "The source is published at github.com/phwl/wavedeck and is built with Xcode or Swift Playgrounds.",
  "The source is published in the GitHub repository phwl/wavedeck, where the application is held in the folder app. It may "
  "be downloaded as a ZIP archive or cloned, and it is built with Xcode 16 or later once a development team has been chosen "
  "for signing. A free Apple account is sufficient. The application runs on iPadOS 17 and macOS 14 or later, and the unit "
  "tests run without a radio. The same Swift files can also be used in Swift Playgrounds. Since the radio serves only one "
  "client at a time, any other client must be closed before the first connection."),
 (21, 12, "Installation", "Radio Settings",
  "Four groups of settings are made on the IC-705, in station (network) or access point mode.",
  "Four groups of settings are required on the IC-705. Network control must be enabled under the remote settings, and a user "
  "identifier and password must be defined. The MOD input settings must select WLAN, since otherwise the audio sent from the "
  "application is ignored. The CI-V address should remain at its default of A4, and CI-V Transceive allows changes at the "
  "front panel to appear at once. The connection type determines the address of the radio, which is fixed at 192.168.59.1 in "
  "access point mode. The Internet Access Line should be left at its default of FTTH. Changes to the network settings take "
  "effect when the radio is restarted. The Wi-Fi interface of the IC-705 has a short range and is easily disturbed, so the "
  "radio is best kept near the access point. On a router, a channel width of 20 MHz and one of the non-overlapping "
  "channels 1, 6 or 11 are recommended by the kappanhang authors, and a restart of the radio sometimes clears a "
  "connection that cannot otherwise be made."),
]

callouts = json.load(open("callouts.json"))
legend = ["Connection, keys, Packet", "Frequency and tuning step", "RIT offset", "Repeater shift and DATA", "Mode",
          "Bands and volume", "S-meter", "Filters, P.AMP, ATT, AGC, NB, NR", "AF, RF and SQL levels",
          "Transmit controls and meters", "Scope mode, span, level, speed", "Pause and waterfall display",
          "Spectrum, waterfall, tuned frequency"]

for idx, fig, tag, title, lead, notes in content:
    s = slides[idx]
    prepare_content(s, tag, title, lead)
    if fig is not None:
        transplant(fig, s)
    else:
        # Interface tour: screenshot with numbered markers and a key, in the template's card style.
        img = Image.open("ui.png")
        ih = 3.45
        iw = ih * img.width / img.height
        x0, y0 = 0.61, 1.38
        p = s.shapes.add_picture("ui.png", Inches(x0), Inches(y0), Inches(iw), Inches(ih))
        p.name = "Main window"
        for k, (u, v) in callouts.items():
            marker(s, x0 + u * iw, y0 + v * ih, 0.16, int(k), f"Marker {k}")
        kx, ky = x0 + iw + 0.3, y0
        card = s.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(kx), Inches(ky), Inches(9.39 - kx), Inches(ih))
        card.name = "Key card"; card.adjustments[0] = 0.04; card.shadow.inherit = False
        card.fill.solid(); card.fill.fore_color.rgb = RGBColor(0xF2, 0xF2, 0xF2); card.line.fill.background()
        step = (ih - 0.2) / len(legend)
        for i, text in enumerate(legend, start=1):
            cy = ky + 0.1 + (i - 0.5) * step
            marker(s, kx + 0.22, cy, 0.19, i, f"Key marker {i}")
            textbox(s, kx + 0.38, cy - step / 2, 9.39 - kx - 0.45, step, text, size=10, name=f"Key {i}")
    set_notes(s, notes)

# ---- CI-V command groups (slide 11)
GROUPS = [
    ("00 01 03 04 05 06", "Frequency and mode", "Read, set and report the operating frequency and mode", True),
    ("25 26", "Other VFO", "Frequency and mode of either VFO without switching", False),
    ("07 08", "VFO and memory selection", "VFO A or B, A = B, swap, memory mode and group", False),
    ("09 0A 0B", "Memory channels", "Write, recall to the VFO and clear; contents through 1A 00", False),
    ("0D 0F", "Duplex and split", "Repeater offset, simplex, DUP−, DUP+ and split", True),
    ("0E 10", "Scan and tuning step", "Start and stop scans, set the dial step", False),
    ("11 21", "Attenuator and RIT", "20 dB attenuator, RIT offset and RIT on/off", True),
    ("14", "Levels (19)", "AF, RF, SQL, RF power, mic gain, NR, PBT, CW pitch", True),
    ("15", "Meters (10)", "S-meter, squelch state, power, SWR, ALC, COMP, Vd, Id", True),
    ("16", "Function switches (19)", "Preamp, AGC, NB, NR, notch, tone, TSQL, VOX", True),
    ("1B", "Tones and codes", "Tone and TSQL frequencies, DTCS and CSQL codes", True),
    ("1A", "Settings", "Band stacking, filter width, menu items (1A 05), DATA mode (1A 06)", True),
    ("1C 17 28", "Transmit", "PTT, antenna tuner, TX frequency, CW and voice messages", True),
    ("27", "Scope (16)", "Waveform data, mode, span, edges, reference, speed", True),
    ("19 18 13", "Radio", "Transceiver ID read at login, power on/off, speech", True),
    ("FB FA", "Replies", "Acknowledgement (OK) or refusal (NG) of a set command", True),
]
cs = slides[10]
prepare_content(cs, "Protocol", "CI-V Command Groups",
                "The commands are grouped by their first byte, and those used by WaveDeck are marked in orange.")
cols, rows = 4, 4
x0, y0, gw, gh, gap = 0.61, 1.36, 8.78, 3.6, 0.1
cw, ch = (gw - (cols - 1) * gap) / cols, (gh - (rows - 1) * gap) / rows
GREY = RGBColor(0x8C, 0x8C, 0x8C)
for i, (codes, name, desc, used) in enumerate(GROUPS):
    c, r = i % cols, i // cols
    x, y = x0 + c * (cw + gap), y0 + r * (ch + gap)
    card = cs.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(cw), Inches(ch))
    card.name = f"Group {i + 1}"; card.adjustments[0] = 0.08; card.shadow.inherit = False
    card.fill.solid(); card.fill.fore_color.rgb = RGBColor(0xF2, 0xF2, 0xF2); card.line.fill.background()
    chip_w = 0.12 + 0.235 * len(codes.split())
    chip = cs.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x + 0.08), Inches(y + 0.08), Inches(chip_w), Inches(0.22))
    chip.name = f"Group {i + 1} codes"; chip.adjustments[0] = 0.3; chip.shadow.inherit = False
    chip.fill.solid(); chip.fill.fore_color.rgb = OCHRE if used else GREY; chip.line.fill.background()
    tf = chip.text_frame; tf.margin_left = tf.margin_right = Emu(18288); tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    pr = tf.paragraphs[0]; pr.alignment = PP_ALIGN.CENTER
    run = pr.add_run(); run.text = codes
    run.font.size = Pt(9); run.font.bold = True; run.font.name = "Courier New"; run.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    textbox(cs, x + 0.06, y + 0.31, cw - 0.12, 0.22, name, size=10.5, bold=True, name=f"Group {i + 1} name")
    tb = textbox(cs, x + 0.06, y + 0.5, cw - 0.12, ch - 0.53, desc, size=9, color=RGBColor(0x40, 0x40, 0x40),
                 name=f"Group {i + 1} description")
    tb.text_frame.vertical_anchor = MSO_ANCHOR.TOP
set_notes(cs, "CI-V commands are identified by their first byte, and many groups use a second byte to select an item "
    "within the group. The slide summarises the commands of the IC-705 as listed in Icom's CI-V reference guide and in the "
    "IC-705 definition file of wfview, which together describe about 140 commands. The groups in orange are used by "
    "WaveDeck, and those in grey are available but not yet used. The simplest commands read or set a single value, such "
    "as the frequency through 03 and 05. The larger groups behave as tables: 14 holds nineteen continuously variable "
    "levels, 15 holds ten meters, 16 holds nineteen on and off functions, and 27 holds the sixteen scope settings together "
    "with the waveform data. The group 1A is the most varied, since it gives access to memory contents, band stacking "
    "registers and filter widths, and its subcommand 05 reaches almost every item of the set mode menu by number, which "
    "is how the MOD input is set to WLAN. Commands 00 and 01 are sent by the radio without a request whenever the dial or "
    "mode changes, and FB and FA are the replies that confirm or refuse a setting. The command 19 00 returns the transceiver "
    "ID, which identifies the model whatever name the owner has given the radio, and it is read at login to choose the "
    "profile. The profile for the IC-9700 also uses 07 D0 and 07 D2 to select and read the main band and 16 5A to read "
    "satellite mode, which the IC-705 does not have. Further commands for D-STAR and GPS data are documented in the "
    "reference guide but are omitted here.")

# ---- Implementation in Swift (slide 14): figures, chart of code per layer, frameworks
from pptx.chart.data import CategoryChartData
from pptx.enum.chart import XL_CHART_TYPE, XL_LABEL_POSITION
sw = slides[13]
prepare_content(sw, "Software", "Implementation in Swift",
                "The application is written entirely in Swift and SwiftUI, and no third-party packages are used.")
stats = [("7,200", "lines of Swift code"), ("68", "source files in five layers"), ("80", "unit tests, run without a radio")]
for i, (num, label) in enumerate(stats):
    y = 1.42 + i * 0.86
    card = sw.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(0.61), Inches(y), Inches(2.75), Inches(0.76))
    card.name = f"Stat {i + 1}"; card.adjustments[0] = 0.08
    card.fill.solid(); card.fill.fore_color.rgb = RGBColor(0xF2, 0xF2, 0xF2); card.line.fill.background()
    textbox(sw, 0.7, y + 0.04, 1.2, 0.68, num, size=24, bold=True, color=OCHRE, name=f"Stat {i + 1} value")
    textbox(sw, 1.85, y + 0.04, 1.48, 0.68, label, size=10.5, name=f"Stat {i + 1} label")
cd = CategoryChartData()
cd.categories = ["Graphical interface", "Transport", "Radio control", "CI-V codec", "Packet (TNC)"]
cd.add_series("Lines of code", (3630, 1285, 989, 587, 663))
gf = sw.shapes.add_chart(XL_CHART_TYPE.BAR_CLUSTERED, Inches(3.6), Inches(1.36), Inches(5.79), Inches(2.6), cd)
gf.name = "Code per layer"
ch = gf.chart
ch.has_legend = False
ch.has_title = True
ch.chart_title.text_frame.text = "Lines of code per layer"
tr = ch.chart_title.text_frame.paragraphs[0].runs[0]
tr.font.size = Pt(11); tr.font.bold = True; tr.font.name = "Arial"; tr.font.color.rgb = RGBColor(0x40, 0x40, 0x40)
plot = ch.plots[0]; plot.gap_width = 60; plot.has_data_labels = True
dl = plot.data_labels; dl.position = XL_LABEL_POSITION.OUTSIDE_END; dl.number_format = "#,##0"; dl.number_format_is_linked = False
dl.font.size = Pt(10); dl.font.name = "Arial"; dl.font.color.rgb = RGBColor(0x40, 0x40, 0x40)
ser = plot.series[0]; ser.format.fill.solid(); ser.format.fill.fore_color.rgb = OCHRE
cat = ch.category_axis; cat.reverse_order = True; cat.tick_labels.font.size = Pt(10); cat.tick_labels.font.name = "Arial"
cat.format.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF); cat.has_major_gridlines = False
val = ch.value_axis; val.visible = False; val.has_major_gridlines = False; val.maximum_scale = 3900
# Frameworks and platforms
chips = ["SwiftUI", "Network", "AVFoundation", "Security", "MapKit", "CoreLocation"]
textbox(sw, 3.6, 4.04, 1.1, 0.26, "Frameworks", size=10, bold=True, color=RGBColor(0x59, 0x59, 0x59), name="Frameworks label")
x = 4.72
for c in chips:
    w = 0.14 + 0.064 * len(c)
    chip = sw.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(4.06), Inches(w), Inches(0.24))
    chip.name = f"Framework {c}"; chip.adjustments[0] = 0.3
    chip.fill.solid(); chip.fill.fore_color.rgb = RGBColor(0xF2, 0xF2, 0xF2); chip.line.fill.background()
    tf = chip.text_frame; tf.margin_left = tf.margin_right = Emu(18288); tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    pr = tf.paragraphs[0]; pr.alignment = PP_ALIGN.CENTER
    r = pr.add_run(); r.text = c; r.font.size = Pt(9.5); r.font.name = "Arial"; r.font.color.rgb = RGBColor(0, 0, 0)
    x += w + 0.06
textbox(sw, 3.6, 4.36, 5.79, 0.26,
        "One multiplatform target for iPadOS 17 and macOS 14, also usable in Swift Playgrounds",
        size=10, color=RGBColor(0x59, 0x59, 0x59), name="Platforms")
set_notes(sw, "WaveDeck is written entirely in Swift, with the user interface in SwiftUI, and it depends on no "
    "third-party packages. The RS-BA1 protocol is built on Apple's Network framework, audio on AVFoundation, and the "
    "password is held in the system keychain through the Security framework, the APRS map is drawn with MapKit, and the position for APRS beacons is taken from Core Location. The source "
    "amounts to about 9,350 lines in 68 files, of which about 7,200 are code and the remainder comments and blank lines, and "
    "it defines some 165 types. The chart gives the code in each of the four layers and in the packet layer, which stands "
    "beside them. The graphical interface is the largest, since it holds the views, "
    "the keyboard map and the audio playback and capture, while the codec layer is the smallest because it consists only "
    "of pure functions that translate between commands and bytes. All radio state and all interface updates are confined "
    "to the main actor, network input is handled on a background queue, and the code compiles under the strict concurrency "
    "checking of Swift 6 as well as under Swift 5. A single multiplatform target builds the application for the iPad and "
    "for the Mac, and the same files can be opened in Swift Playgrounds. Eighty unit tests cover the codec, the packet "
    "formats, the tuning logic, the software TNC, APRS and messaging, several of them using packets captured from a real IC-705, and none of them requires a "
    "radio.")

GREY_TXT = RGBColor(0x40, 0x40, 0x40)


def card(slide, x, y, w, h, name):
    c = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    c.name = name; c.adjustments[0] = 0.05
    c.fill.solid(); c.fill.fore_color.rgb = RGBColor(0xF2, 0xF2, 0xF2); c.line.fill.background()
    return c


def lines_box(slide, x, y, w, h, rows, name):
    """Text box of (text, size, bold, colour, font) rows, one paragraph each."""
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h)); tb.name = name
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = Emu(36576); tf.margin_top = tf.margin_bottom = Emu(18288)
    for i, (text, size, bold, color, font) in enumerate(rows):
        para = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        para.space_after = Pt(2)
        r = para.add_run(); r.text = text
        r.font.size = Pt(size); r.font.bold = bold; r.font.name = font or "Arial"; r.font.color.rgb = color
    return tb


def link_lead(slide, before, url_text, after=""):
    """Rewrite the Lead so that the repository address is a live link."""
    for sh in slide.shapes:
        if sh.name == "Lead":
            para = sh.text_frame.paragraphs[0]
            proto = para.runs[0]
            size, color = proto.font.size, RGBColor(0, 0, 0)
            for r in list(para.runs):
                r._r.getparent().remove(r._r)
            for text, link in ((before, False), (url_text, True), (after, False)):
                if not text: continue
                r = para.add_run(); r.text = text
                r.font.size = size; r.font.name = "Arial"
                r.font.color.rgb = OCHRE if link else color
                if link: r.hyperlink.address = REPO_URL


# ---- Repository organisation (slide 20)
rp = slides[19]
prepare_content(rp, "Software", "Repository Organisation", "")
link_lead(rp, "The application and the documentation are held in app and doc at ", "github.com/phwl/wavedeck", ".")
groups = [
    ("Source code", [("app/WaveDeck/App", "entry point"), ("app/WaveDeck/Transport", "RS-BA1 protocol over UDP"),
                     ("app/WaveDeck/CIV", "CI-V codec"), ("app/WaveDeck/Radio", "radio control and state"),
                     ("app/WaveDeck/GUI", "SwiftUI views, audio, keys"),
                     ("app/WaveDeck/Packet", "software TNC and APRS")]),
    ("Project and tests", [("app/WaveDeck.xcodeproj", "Xcode project, one target"), ("app/Info.plist", "permission texts"),
                           ("app/WaveDeckTests", "80 unit tests")]),
    ("Documentation", [("README.md", "overview and quick start"), ("doc/MANUAL.md", "user and technical manual"),
                       ("doc/WaveDeck-overview.pptx", "this presentation"), ("doc/figures", "figures and their source")]),
    ("Tools and licences", [("app/scripts/check-layers.sh", "layer check"),
                            ("app/scripts/check-brackets.py", "bracket check"),
                            ("LICENSE", "MIT License for WaveDeck"), ("LICENSES", "third-party licence texts")]),
]
pos = [(0.61, 1.38, 4.3, 1.62), (5.09, 1.38, 4.3, 1.62), (0.61, 3.1, 4.3, 1.62), (5.09, 3.1, 4.3, 1.62)]
for gi, ((title, items), (x, y, w, h)) in enumerate(zip(groups, pos), start=1):
    card(rp, x, y, w, h, f"Folder group {gi}")
    rows = [(title, 11, True, RGBColor(0, 0, 0), None)]
    for path, desc in items:
        rows.append((path, 9.5, True, OCHRE, "Courier New"))
        rows[-1] = (path + "   ", 9.5, True, OCHRE, "Courier New")
    tb = lines_box(rp, x + 0.12, y + 0.08, w - 0.24, h - 0.12, [rows[0]], f"Folder group {gi} text")
    tf = tb.text_frame
    for path, desc in items:
        para = tf.add_paragraph(); para.space_after = Pt(1)
        r1 = para.add_run(); r1.text = path
        r1.font.size = Pt(9.5); r1.font.bold = True; r1.font.name = "Courier New"; r1.font.color.rgb = OCHRE
        r2 = para.add_run(); r2.text = "   " + desc
        r2.font.size = Pt(9.5); r2.font.name = "Arial"; r2.font.color.rgb = GREY_TXT
set_notes(rp, "The source is published at github.com/phwl/wavedeck. The application is held in the folder app and the "
    "documentation in the folder doc, so that the two can be found and revised independently. The Swift source is divided into one folder per layer, matching the architecture described earlier, so "
    "that the transport, codec, radio-control and interface code can each be found and changed in one place. The Xcode "
    "project builds the application from these folders through a single multiplatform target, and the unit tests are held "
    "in a separate folder that only Xcode uses. The documentation comprises the README, the manual and this presentation, "
    "and the figures are kept both as images and as editable PowerPoint drawings, together with the scripts that generate "
    "them. Two small scripts check the layer boundaries and the balance of brackets without requiring Xcode, and the "
    "licence text for the password table taken from kappanhang is kept in the LICENSES folder. WaveDeck itself is released "
    "under the MIT License, the same licence as kappanhang, and its text is held in the file LICENSE.")

# Install slide: make the address a live link
link_lead(slides[20], "The source is published at ", "github.com/phwl/wavedeck", " and is built with Xcode or Swift Playgrounds.")

# ---- Development with Claude (slide 24)
dv = slides[23]
prepare_content(dv, "Development", "Development with Claude",
                "The code and the documentation were written by Claude at the author's direction.")
cols = [
    ("The author", [
        "Set the requirements and made the design decisions",
        "Built every version in Xcode and tested it on an IC-705",
        "Supplied console logs, stack traces and screenshots",
        "Provided the wfview source and the slide template"]),
    ("Claude (Opus 5.5)", [
        "Wrote the Swift source, unit tests and check scripts",
        "Verified the protocol against wfview and kappanhang",
        "Diagnosed faults from the logs and corrected the code",
        "Wrote the README and manual, drew the figures and built these slides"]),
]
for ci, (title, items) in enumerate(cols):
    x = 0.61 + ci * 4.48
    card(dv, x, 1.38, 4.3, 1.62, f"Role {ci + 1}")
    rows = [(title, 12, True, OCHRE if ci else RGBColor(0, 0, 0), None)] + [("• " + t, 10, False, GREY_TXT, None) for t in items]
    lines_box(dv, x + 0.12, 1.45, 4.06, 1.5, rows, f"Role {ci + 1} text")
# Iteration loop
loop = ["Request", "Code from Claude", "Build and test in Xcode", "Log or screenshot", "Fix from Claude"]
lx = 0.61
for i, t in enumerate(loop):
    w = 1.55
    chip = dv.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(lx), Inches(3.25), Inches(w), Inches(0.42))
    chip.name = f"Loop {i + 1}"; chip.adjustments[0] = 0.2
    chip.fill.solid(); chip.fill.fore_color.rgb = OCHRE if i % 2 else RGBColor(0x41, 0x41, 0x41); chip.line.fill.background()
    tf = chip.text_frame; tf.margin_left = tf.margin_right = Emu(18288); tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    pr = tf.paragraphs[0]; pr.alignment = PP_ALIGN.CENTER
    r = pr.add_run(); r.text = t; r.font.size = Pt(9.5); r.font.bold = True; r.font.name = "Arial"; r.font.color.rgb = RGBColor(0xFF, 0xFF, 0xFF)
    if i < len(loop) - 1:
        ln = dv.shapes.add_connector(1, Inches(lx + w + 0.02), Inches(3.46), Inches(lx + w + 0.2), Inches(3.46))
        ln.name = f"Loop arrow {i + 1}"; ln.line.color.rgb = RGBColor(0x8C, 0x8C, 0x8C); ln.line.width = Pt(1.25)
        ln.line._get_or_add_ln().append(copy.deepcopy(ARROW_END))
    lx += w + 0.22
textbox(dv, 0.61, 3.78, 8.78, 0.3,
        "Claude had no Swift compiler or radio, so every build and every test on the air was carried out by the author.",
        size=10, color=RGBColor(0x59, 0x59, 0x59), name="Limitation")
set_notes(dv, "The application, its tests, the README, the manual, the figures and this presentation were written by Claude, "
    "the AI model developed by Anthropic, working as Claude Opus 5.5 in the Claude app with a Linux workspace for running "
    "scripts and checking files. The author set the requirements, chose between the options that Claude proposed, and "
    "supplied the material that Claude could not obtain for itself, namely the wfview source, the presentation template "
    "and every observation of the real radio. The work proceeded as a loop. A request led to new code, the author built it "
    "in Xcode and tried it on the IC-705, and any failure was returned as a console log, a stack trace or a screenshot, "
    "from which Claude identified the fault and corrected it. Claude had no Swift compiler and no access to the radio, so "
    "its own checks were limited to Python models of the arithmetic, scripts that verify brackets and layer boundaries, "
    "and comparison with the open-source implementations. Faults such as the lost login replies, the dropped audio stream, "
    "the interface hang and the transmit audio were therefore found on the air and fixed from the evidence that the author "
    "supplied.")

# ---- Development time (slide 25)
dt = slides[24]
prepare_content(dt, "Development", "Development Time",
                "The work was carried out on 13 December 2026, from the first request to the first QSO on iPad.")
stats = [("1 day", "from first request to first QSO on iPad"), ("≈7½ h", "elapsed, 15:00 to 22:30 AEDT")]
for i, (num, label) in enumerate(stats):
    x = 0.61 + i * 4.47
    card(dt, x, 1.38, 4.31, 0.72, f"Time stat {i + 1}")
    textbox(dt, x + 0.08, 1.42, 1.25, 0.64, num, size=22, bold=True, color=OCHRE, name=f"Time stat {i + 1} value")
    textbox(dt, x + 1.3, 1.42, 2.9, 0.64, label, size=10, name=f"Time stat {i + 1} label")
# Timeline, times in the labels, labels on four rows to keep them apart
t0, t1, ax0, ax1, ay = 14.5, 22.9, 0.9, 9.3, 3.3
def tx(h): return ax0 + (h - t0) / (t1 - t0) * (ax1 - ax0)
axis = dt.shapes.add_connector(1, Inches(ax0), Inches(ay), Inches(ax1), Inches(ay))
axis.name = "Timeline"; axis.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF); axis.line.width = Pt(2)
events = [
    (15.0, "15:00  First request, research", 1), (16.0, "16:00  Login and link fixed", -1),
    (16.83, "16:50  Tuning, bands, axis", 1), (17.75, "17:45  Interface hang fixed", -2),
    (18.08, "18:05  Pause, first manual", 2), (19.6, "19:35  Transmit working", -1),
    (20.08, "20:05  Receiver controls, duplex", 1), (20.5, "20:30  Access point mode", -2),
    (20.75, "20:45  Figures, deck, template", 2), (22.5, "22:30  First QSO on iPad", -1),
]
offset = {1: -0.52, 2: -0.95, -1: 0.16, -2: 0.58}
for i, (h, label, level) in enumerate(events, start=1):
    x = tx(h)
    ty = ay + offset[level]
    y_from = ay - 0.1 if level > 0 else ay + 0.1
    y_to = ty + 0.4 if level > 0 else ty
    tick = dt.shapes.add_connector(1, Inches(x), Inches(min(y_from, y_to)), Inches(x), Inches(max(y_from, y_to)))
    tick.name = f"Event {i} tick"; tick.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF); tick.line.width = Pt(0.75)
    marker(dt, x, ay, 0.2, i, f"Event {i}")
    textbox(dt, x - 0.68, ty, 1.36, 0.4, label, size=8.5, color=GREY_TXT, align=PP_ALIGN.CENTER, name=f"Event {i} label")
set_notes(dt, "The whole of the work took place on a single day, 13 December 2026, beginning with the first request at about "
    "15:00 and ending with the first contact (QSO) made with the application on an iPad at about 22:30, Sydney time. The "
    "times on the timeline are taken from the files and uploads of the session and are therefore approximate. The first "
    "request was followed by research and by the structure of the application, and the login and connection faults found "
    "on the radio had been fixed by about 16:00. Receive audio, tuning, the band selector and the scope controls followed, "
    "and the interface hang was found and removed at about 17:45. Transmission required the longest period of "
    "investigation, until about 19:35, because the fault lay partly in a radio setting and partly in the reporting of the "
    "transmit state. The evening added the receiver functions, duplex operation, access point mode and the documentation, "
    "and the first QSO followed. The elapsed time of about seven and a half hours includes the building and testing carried "
    "out by the author and the intervals between requests, and so it overstates the time spent writing the code itself.")



# ---- Supported radios (built on the second extra slide, then moved to follow the main window)
sr = slides[26]
prepare_content(sr, "Introduction", "Supported Radios",
                "Only the IC-705 is supported at present, although the protocol is shared by other Icom network radios.")


def chip(slide, x, y, w, h, text, fill, color, size=12, bold=True, name=None):
    c = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    if name: c.name = name
    c.adjustments[0] = 0.12
    c.fill.solid(); c.fill.fore_color.rgb = fill; c.line.fill.background()
    tf = c.text_frame; tf.margin_left = tf.margin_right = Emu(36576); tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    for li, line in enumerate(text.split("\n")):
        para = tf.paragraphs[0] if li == 0 else tf.add_paragraph()
        para.alignment = PP_ALIGN.CENTER
        r = para.add_run(); r.text = line
        r.font.size = Pt(size); r.font.bold = bold; r.font.name = "Arial"; r.font.color.rgb = color
    return c


WHITE = RGBColor(0xFF, 0xFF, 0xFF); DARK = RGBColor(0x41, 0x41, 0x41)
card(sr, 0.61, 1.38, 2.7, 2.45, "Supported card")
lines_box(sr, 0.73, 1.46, 2.46, 0.6, [("Supported and tested", 11, True, RGBColor(0, 0, 0), None),
                                      ("Built-in Wi-Fi", 9.5, False, GREY_TXT, None)], "Supported heading")
chip(sr, 0.96, 2.08, 2.0, 0.75, "IC-705", OCHRE, WHITE, size=20, name="IC-705 chip")
lines_box(sr, 0.73, 3.0, 2.46, 0.7, [("Tested on iPad and Mac, in station and access point modes", 9.5, False, GREY_TXT, None)],
          "Supported note")
card(sr, 3.5, 1.38, 5.89, 2.45, "Expected card")
lines_box(sr, 3.62, 1.46, 5.6, 0.6, [("Same protocol, expected to work with a radio profile", 11, True, RGBColor(0, 0, 0), None),
                                     ("Built-in RS-BA1 server on Ethernet, reached over Wi-Fi through the router", 9.5, False, GREY_TXT, None)],
          "Expected heading")
others = ["IC-7610", "IC-9700 †", "IC-7760", "IC-905 *", "IC-7850", "IC-7851", "IC-7800 *", "IC-7700 *"]
cw2, ch2, g2 = 1.28, 0.55, 0.1
for i, name in enumerate(others):
    cx = 3.7 + (i % 4) * (cw2 + g2); cy = 2.05 + (i // 4) * (ch2 + 0.12)
    chip(sr, cx, cy, cw2, ch2, name, DARK, WHITE, size=12, name=f"Radio chip {i + 1}")
lines_box(sr, 3.62, 3.3, 5.6, 0.45, [("† profile written from Icom's guide, not yet tested.  * with suitable firmware: IC-905 recent, IC-7800 3.00+, IC-7700 2.00+",
                                      9, False, GREY_TXT, None)], "Firmware note")
lines_box(sr, 0.61, 3.93, 8.78, 0.3, [("Needed for each further radio", 10.5, True, RGBColor(0, 0, 0), None)], "Needs heading")
needs = ["Model identified\nat login (19 00)", "Menu commands\n(1A 05) per model", "Scope width, parts,\nmain or sub", "Bands, modes,\nlevels, power",
         "Testing by an owner,\nwith logs"]
nw, ng = 1.68, 0.095
for i, t in enumerate(needs):
    c = chip(sr, 0.61 + i * (nw + ng), 4.25, nw, 0.52, t, RGBColor(0xFF, 0xFF, 0xFF), DARK, size=9, bold=False, name=f"Need {i + 1}")
    c.line.color.rgb = OCHRE; c.line.width = Pt(1)
set_notes(sr, "At present WaveDeck supports only the IC-705, which is the radio on which it has been developed and tested, both on "
    "an iPad and on a Mac running macOS, with the radio both joined to an existing network and acting as an access point. "
    "The RS-BA1 protocol is not specific to that radio, however. It is the protocol of Icom's RS-BA1 server, and the same "
    "server is built into a number of other Icom transceivers. The IC-705 is the only one with a wireless interface of its "
    "own. The others, namely the IC-7610, the IC-9700, the IC-7760, the IC-7850 and IC-7851, the IC-905, and the IC-7800 and "
    "IC-7700 with later firmware, are joined to the network by Ethernet, and an iPad or Mac on the same network can reach "
    "them over Wi-Fi through the router. These radios should work once a profile has been written for each, giving its CI-V "
    "address, its bands and modes and the width of its scope data, together with any commands that differ from those of the "
    "IC-705. The network layer needs no change, since it is common to all of these servers. The CI-V address differs from "
    "model to model, although it is reported by the radio when the session is established and could be read from there. "
    "The commands that address numbered menu items differ as well, so that the command used by the IC-705 to select WLAN "
    "audio would alter an unrelated setting on another radio, and such commands must therefore be confined to the profile "
    "of the radio for which they were written. The scope data differ in width, and the IC-7610 and IC-7851 divide each "
    "sweep into several parts and report main and sub receivers separately. The bands, modes, attenuator and preamplifier "
    "steps, power range and meter calibration differ too, and frequencies above 10 GHz on the IC-905 need a longer "
    "frequency field. Each profile would finally need to be tested by an owner of the radio, with console logs, in the "
    "way that the IC-705 support was developed. Reports from owners of these radios would be welcome. Two steps have "
    "since been taken. The model is now identified at login from the transceiver ID returned by the command 19 00 and "
    "shown at the right of the connection bar, and the menu items and other values that differ between radios are held "
    "in the profile. A profile for the IC-9700 has been written from Icom's reference guide, marked with a dagger on the "
    "slide. It selects the main band, on which alone the IC-9700 transmits, reports satellite mode, and converts the "
    "power meter with the maximum power of each band, but it has not yet been tested with a radio.")


# ---- Packet radio and APRS (built on the third extra slide, moved after Transmit Safeguards)
pk = slides[27]
prepare_content(pk, "Software", "Packet Radio and APRS",
                "Packets are received and sent by a software TNC, and APRS positions and messages are handled.")
chains = [
    ("Receive", [("Radio audio", "16 kHz, or 8"), ("Two paths", "18 slicers"), ("Bit clock", "digital PLL"),
                 ("HDLC", "flags, FCS"), ("AX.25", "addresses, info"), ("APRS", "map, stations")]),
    ("Transmit", [("APRS", "beacon, message"), ("AX.25, HDLC", "FCS, stuffing"), ("AFSK", "TX delay flags"),
                  ("CSMA", "clear, p = 0.63"), ("PTT and clip", "paced, whole"), ("Radio", "FM, 145.175")]),
]
bw, bg = 1.17, 0.152
for row, (label, stages) in enumerate(chains):
    y = 1.42 + row * 0.92
    textbox(pk, 0.61, y + 0.2, 0.8, 0.32, label, size=10.5, bold=True, name=f"{label} label")
    for i, (name, sub) in enumerate(stages):
        x = 1.45 + i * (bw + bg)
        last = i == len(stages) - 1
        fill = OCHRE if last else (DARK if i == 0 else RGBColor(0xF2, 0xF2, 0xF2))
        colour = WHITE if i == 0 or last else RGBColor(0, 0, 0)
        box = chip(pk, x, y, bw, 0.72, name + "\n" + sub, fill, colour, size=9.5, bold=False, name=f"{label} {i + 1}")
        box.text_frame.paragraphs[0].runs[0].font.bold = True
        if not last:
            textbox(pk, x + bw - 0.03, y + 0.17, bg + 0.06, 0.36, "›", size=15, bold=True, color=OCHRE,
                    align=PP_ALIGN.CENTER, name=f"{label} arrow {i + 1}")
results = [("6 dB", "SNR at which every frame decoded, 16\u00a0kHz"),
           ("≈ 5 %", "of noise blocks taken as busy, squelch open"),
           ("300 ms", "default TX delay before each packet")]
for i, (num, label) in enumerate(results):
    x = 0.61 + i * 2.96
    card(pk, x, 3.32, 2.86, 0.66, f"Result {i + 1}")
    textbox(pk, x + 0.1, 3.36, 1.1, 0.58, num, size=20, bold=True, color=OCHRE, name=f"Result {i + 1} value")
    textbox(pk, x + 1.2, 3.36, 1.6, 0.58, label, size=9.5, name=f"Result {i + 1} label")
textbox(pk, 0.61, 4.12, 8.78, 0.55,
        "The Packet screen offers Monitor, Stations, Map, Messages, Beacon and Recordings views. Beacons are sent every 30 s "
        "to 1 h, messages are resent until acknowledged, and received audio is recorded as 16-bit WAV files for testing.",
        size=10, color=GREY_TXT, name="Screen note")
set_notes(pk, "A terminal node controller, or TNC, is the modem and framing device that joins a radio to packet software. "
    "Both its halves are implemented in WaveDeck in software, in a packet layer that stands beside the other four and "
    "depends on none of them. On reception, each tone of the Bell 202 modem is measured by correlation over 1.125 ms, a little more than one bit, "
    "with the two amplitudes normalised separately so that FM twist is removed, the bit timing is recovered by a "
    "digital phase-locked loop, and the bits are decoded from NRZI, unstuffed and checked against the frame check "
    "sequence. A second decoder runs beside the first after a 900 to 2500 Hz band-pass filter, which removes the "
    "low-frequency noise of FM reception, so that weak packets are also decoded. On each path the two amplitudes are compared "
    "in nine slicers, with gains on the 2200 Hz tone from minus 3 to plus 9 dB, the multiple-slicer method of Dire Wolf, so that "
    "a residual difference in tone level is tolerated. The AX.25 fields are then separated and APRS reports decoded, including the compressed and Mic-E forms. "
    "On transmission the chain is reversed. A position report is built from the location of the iPad, since the IC-705 "
    "does not send its own GPS position over the network, framed, preceded by 300 ms of flags and converted into tones. "
    "The channel is used only when no packet is being heard, by the p-persistent CSMA rule, and the audio is sent as one "
    "clip that is paced out but never shortened, with the transmitter released once it has been played. Busy-channel "
    "detection relies on the flags, so the decoder must be running. The figures come from simulation with signals made "
    "by the matching modulator. A beacon is sent once, or repeatedly at an interval of between 30 seconds, which is meant "
    "for testing, and one hour. APRS messages addressed to the station are acknowledged automatically, repeats are "
    "acknowledged again but shown once, and outgoing messages are numbered and resent after 30, 60, 120 and 240 seconds "
    "until they are acknowledged. The code was written from the AX.25 and APRS specifications, and no code was taken "
    "from other packet software.")

# ---- Related work (built on the extra slide at the end, then moved to follow the protocol stack)
rw = slides[25]
prepare_content(rw, "Protocol", "Related Work", "The protocol has been documented by two open-source clients, written for different purposes.")
cols = [
    ("wfview", "C++ and Qt.  Windows, macOS, Linux", [
        ("Role", "Full control, spectrum and waterfall for the network-capable Icom radios"),
        ("Radios", "Many Icom models, each described by a rig file"),
        ("Licence", "GPLv3"),
        ("Use here", "Reference for packet layouts, field offsets and the connection sequence. No code taken.")]),
    ("kappanhang", "Go.  Linux", [
        ("Role", "Bridge for other software, with a virtual sound card, rigctld for Hamlib, a virtual serial port and TCP port 4531"),
        ("Radios", "IC-705, IC-9700, IC-7610, IC-785x"),
        ("Licence", "MIT"),
        ("Use here", "Password table (algorithm by W6EL), radio settings and Wi-Fi advice")]),
    ("WaveDeck", "Swift and SwiftUI.  iPadOS, macOS", [
        ("Role", "Self-contained display and control on a tablet or a Mac, with no other software needed"),
        ("Radios", "IC-705, with others to follow"),
        ("Licence", "MIT, as for kappanhang"),
        ("Next", "A rigctld server and profiles for other radios")]),
]
cw, gap, cy, ch = 2.8, 0.19, 1.38, 2.9
for ci, (name, sub, rows) in enumerate(cols):
    x = 0.61 + ci * (cw + gap)
    card(rw, x, cy, cw, ch, f"Client {ci + 1}")
    tb = lines_box(rw, x + 0.12, cy + 0.1, cw - 0.24, ch - 0.2,
                   [(name, 13, True, OCHRE if name == "WaveDeck" else RGBColor(0, 0, 0), None),
                    (sub, 9.5, False, GREY_TXT, None)], f"Client {ci + 1} text")
    tf = tb.text_frame
    for label, text in rows:
        para = tf.add_paragraph(); para.space_before = Pt(5); para.space_after = Pt(0)
        r = para.add_run(); r.text = label
        r.font.size = Pt(8.5); r.font.bold = True; r.font.name = "Arial"; r.font.color.rgb = OCHRE
        para = tf.add_paragraph(); para.space_after = Pt(0)
        r = para.add_run(); r.text = text
        r.font.size = Pt(9.5); r.font.name = "Arial"; r.font.color.rgb = RGBColor(0, 0, 0)
set_notes(rw, "Since Icom has not published the RS-BA1 protocol, its structure is known only from independent "
    "implementations, of which two are relevant here. The wfview project, written in C++, provides full control and a "
    "spectrum display for the network-capable Icom radios, and it served as the reference against which the packet layouts "
    "and the connection sequence of WaveDeck were checked. No code was taken from it. The kappanhang client, written in Go "
    "for Linux, has no display of its own. It acts as a bridge, presenting the radio to other programs as a sound card, a "
    "Hamlib rigctld server and a serial port, so that software such as WSJT-X can use the radio over Wi-Fi. The table used "
    "to obfuscate the user identifier and password was taken from kappanhang under the MIT licence, and its authors credit "
    "the algorithm to W6EL. Its documentation also contributed the advice on radio settings and on the Wi-Fi link. "
    "WaveDeck differs from both in being a self-contained application for a tablet. A rigctld server of the kind that "
    "kappanhang offers, and profiles for the other radios that share the protocol, are natural extensions.")

# ---- Installing on the iPad with Xcode (extra slide, moved after Installation from GitHub)
ip = slides[28]
prepare_content(ip, "Installation", "Installing on the iPad",
                "The application is installed from Xcode on a Mac, with a few steps needed only once.")
IPAD_STEPS = [
    ("iPad", "Connect", ["iPad joined to the Mac by cable", "and unlocked", "Trust This Computer accepted"]),
    ("iPad", "Developer Mode", ["Settings ▸ Privacy & Security", "▸ Developer Mode on", "the iPad then restarts"]),
    ("Mac", "Signing", ["WaveDeck target ▸ Signing", "& Capabilities ▸ Team", "(free Apple account)"]),
    ("Mac", "Run destination", ["the iPad by name, under iOS Devices", "not My Mac, Designed for iPad", "or a simulator"]),
    ("Mac", "Build and run", ["Product ▸ Run (⌘R)", "first build takes some minutes", "iOS platform in Settings ▸ Components"]),
    ("iPad", "Trust the developer", ["Settings ▸ General ▸ VPN &", "Device Management ▸ Trust", "(needs internet, not the radio AP)"]),
]
cw_, gap_ = (8.78 - 2 * 0.15) / 3, 0.15
for i, (where, title, lines) in enumerate(IPAD_STEPS):
    x = 0.61 + (i % 3) * (cw_ + gap_)
    y = 1.38 + (i // 3) * 1.38
    colour = OCHRE if where == "iPad" else RGBColor(0x1A, 0x34, 0x5E)
    chip(ip, x, y, cw_, 0.36, f"{i + 1}  {title}  ({where})", colour, WHITE, size=11, name=f"Step {i + 1} title")
    card(ip, x, y + 0.4, cw_, 0.82, f"Step {i + 1} card")
    lines_box(ip, x + 0.08, y + 0.42, cw_ - 0.16, 0.78,
              [(t, 9.5, False, GREY_TXT, None) for t in lines], f"Step {i + 1} text")
    ip.shapes[-1].text_frame.vertical_anchor = MSO_ANCHOR.MIDDLE
    for para in ip.shapes[-1].text_frame.paragraphs:
        para.alignment = PP_ALIGN.CENTER
textbox(ip, 0.61, 4.25, 8.78, 0.3,
        "A free Apple account gives 7 days before reinstalling, a paid one a year. Later builds can be sent over Wi-Fi.",
        size=10, color=RGBColor(0x59, 0x59, 0x59), name="Validity note")
set_notes(ip, "The application is installed on an iPad from Xcode on a Mac. The steps shown in orange are carried out on the "
    "iPad and those in navy in Xcode, and steps 1, 2 and 6 are needed only once. The iPad is joined to the Mac by cable, "
    "unlocked, and the computer is trusted when the iPad asks. Developer Mode is then enabled on the iPad under Settings, "
    "Privacy and Security, after which the iPad restarts. In Xcode a development team is chosen for the WaveDeck target "
    "under Signing and Capabilities, and a free Apple account is enough. The iPad itself is chosen as the run destination "
    "under iOS Devices, since My Mac, My Mac (Designed for iPad) or a simulator would run the application on the Mac "
    "instead. If the iPad is not listed, the iOS platform may first have to be installed under Xcode, Settings, Components. "
    "The first build for a device takes several minutes. When the application is first opened, iPadOS may report an "
    "untrusted developer, and the Apple account is then trusted under Settings, General, VPN and Device Management. That "
    "step needs internet access, so it cannot be done while the iPad is joined to the access point of the radio. Once "
    "installed, the application runs without the Mac. With a free account it must be reinstalled from Xcode after seven "
    "days, and with a paid membership of the Apple Developer Program after a year. Later builds can be sent over Wi-Fi once "
    "Connect via network has been selected for the iPad under Window, Devices and Simulators. Section 6.3 of the manual "
    "gives the same steps in full.")

# ---- APRS decoder (extra slide, moved after Packet Radio and APRS)
dc = slides[29]
prepare_content(dc, "Software", "APRS Decoder",
                "Each packet is examined by nine slicers on each of two paths, to tolerate noise and twist.")
transplant(13, dc)
set_notes(dc, "The receiving half of the TNC is shown in more detail. Audio arrives from the radio at 16 kHz by default, or at "
    "8 kHz when the High-quality audio option in the connection pop-up is cleared, and every stage is defined in seconds and "
    "hertz, so that the same receiver serves either rate. The audio is divided between two paths. On one it is used as "
    "received, and on the other it first passes through a band-pass filter from 900 to 2500 Hz, which removes the "
    "low-frequency noise that an FM receiver produces when the signal is weak. On each path the 1200 and 2200 Hz tones of "
    "the Bell 202 modem are measured by correlation over 1.125 ms, a little more than one bit, and each amplitude is "
    "divided by its own slowly decaying peak, so that most of the difference in level between the tones, known as twist, "
    "is removed. The two levels are then compared in nine slicers, in which the 2200 Hz level is weighted by gains from "
    "minus 3 to plus 9 dB, so that any remaining twist is matched by one of them. This is the multiple-slicer method "
    "published by John Langner, WB2OSZ, for Dire Wolf, reimplemented here without its code. Each slicer has its own bit "
    "clock, a digital phase-locked loop, and its own NRZI and HDLC decoder with a check of the frame check sequence. A "
    "frame found by several slicers is reported once, if the copies end within half the length of the frame. Only the 0 dB slicers are used to judge whether the "
    "channel is busy, so that the extra slicers do not delay transmission. Because the tones are measured once per path, "
    "the eighteen slicers add little work.")

# ---- Twist, correlators and slicers (extra slide, moved after the APRS decoder)
tw = slides[33]
prepare_content(tw, "Software", "Twist, Correlators and Slicers",
                "Twist, an unequal level of the two tones, is absorbed by normalisation and by slicers.")
TW_NAVY = RGBColor(0x1A, 0x34, 0x5E); TW_TEAL = RGBColor(0x3E, 0x8E, 0x7E); TW_DARK = RGBColor(0x59, 0x59, 0x59)


def tw_line(x0, y0, x1, y1, name, color=GREY, width=1.25, arrow=False, dash=False):
    ln = tw.shapes.add_connector(1, Inches(x0), Inches(y0), Inches(x1), Inches(y1))
    ln.name = name; ln.line.color.rgb = color; ln.line.width = Pt(width)
    if dash: ln.line.dash_style = 4                     # dash
    if arrow: ln.line._get_or_add_ln().append(copy.deepcopy(ARROW_END))
    return ln


def tw_caption(x, y, w, h, text, name, size=10, color=GREY_TXT, align=PP_ALIGN.LEFT, top=True):
    tb = textbox(tw, x, y, w, h, text, size=size, color=color, align=align, name=name)
    if top: tb.text_frame.vertical_anchor = MSO_ANCHOR.TOP
    return tb


heads = ["Twist", "Tone correlators", "Slicers"]
captions = [
    "The emphasis applied by the transmitter and by the receiver seldom matches, so that one tone arrives weaker "
    "than the other.",
    "Each tone is measured by correlation over 1.125 ms, about one bit, and divided by its own decaying peak, which "
    "removes most of the twist.",
    "Nine slicers weight the space tone by gains from −3 to +9 dB, so that any remaining twist is matched. Each "
    "has its own bit clock and HDLC decoder."]
CW, CY, CH = 2.87, 1.35, 2.55
for i in range(3):
    cx = 0.55 + i * 3.03
    card(tw, cx, CY, CW, CH, f"Stage card {i + 1}")
    marker(tw, cx + 0.3, CY + 0.28, 0.3, i + 1, f"Stage number {i + 1}")
    textbox(tw, cx + 0.52, CY + 0.1, 2.3, 0.36, heads[i], size=13, bold=True, name=f"Stage heading {i + 1}")
    tw_caption(cx + 0.1, CY + 1.72, CW - 0.2, 0.8, captions[i], f"Stage caption {i + 1}")

# 1 Twist: the two tone levels, 5 dB apart
cx = 0.55; yb = CY + 1.42; hm = 0.8; hs = hm * 10 ** (-5 / 20)
tw_line(cx + 0.35, yb, cx + 2.52, yb, "Twist baseline", color=GREY, width=1)
for name, x, h, fill in (("Mark bar", cx + 0.55, hm, TW_NAVY), ("Space bar", cx + 1.75, hs, OCHRE)):
    b = tw.shapes.add_shape(MSO_SHAPE.RECTANGLE, Inches(x), Inches(yb - h), Inches(0.55), Inches(h))
    b.name = name; b.fill.solid(); b.fill.fore_color.rgb = fill; b.line.fill.background(); b.shadow.inherit = False
tw_line(cx + 1.12, yb - hm, cx + 2.4, yb - hm, "Mark level", color=TW_NAVY, width=1, dash=True)
textbox(tw, cx + 1.6, yb - hm + 0.03, 0.85, 0.3, "−5 dB", size=10, bold=True, color=OCHRE, align=PP_ALIGN.CENTER,
        name="Twist amount")
for name, x, text in (("Mark label", cx + 0.32, "1200 Hz mark"), ("Space label", cx + 1.52, "2200 Hz space")):
    textbox(tw, x, yb + 0.01, 1.0, 0.24, text, size=9, color=GREY_TXT, align=PP_ALIGN.CENTER, name=name)

# 2 Correlators: a burst of 1200 then 2200 Hz, measured against each tone, then normalised
cx = 3.58; x0, x1, yc, amp = cx + 0.15, cx + 1.05, CY + 0.98, 0.2
import math as _m
pts, ph, n = [], 0.0, 90
for k in range(n + 1):
    f = 2.4 if k < n * 0.42 else 4.4                   # cycles across the width: 1200, then 2200 Hz
    ph += 2 * _m.pi * f / n
    pts.append((Inches(x0 + (x1 - x0) * k / n), Inches(yc - amp * _m.sin(ph))))
fb = tw.shapes.build_freeform(pts[0][0], pts[0][1])
fb.add_line_segments(pts[1:], close=False)
wave = fb.convert_to_shape(); wave.name = "Audio waveform"
wave.fill.background(); wave.line.color.rgb = TW_DARK; wave.line.width = Pt(1.5); wave.shadow.inherit = False
tw_line(x0, yc + 0.32, x1, yc + 0.32, "Window bracket", color=GREY, width=1)
for xx in (x0, x1):
    tw_line(xx, yc + 0.26, xx, yc + 0.38, "Window tick", color=GREY, width=1)
textbox(tw, x0 - 0.05, yc + 0.37, x1 - x0 + 0.1, 0.24, "1.125 ms", size=9, color=GREY_TXT, align=PP_ALIGN.CENTER,
        name="Window length")
for name, y, text, fill in (("Mark correlator", CY + 0.6, "× 1200 Hz", TW_NAVY),
                            ("Space correlator", CY + 1.06, "× 2200 Hz", OCHRE)):
    chip(tw, cx + 1.25, y, 0.74, 0.3, text, fill, WHITE, size=9, name=name)
    tw_line(x1 + 0.03, yc, cx + 1.23, y + 0.15, name + " input", arrow=True)
    tw_line(cx + 2.0, y + 0.15, cx + 2.09, y + 0.15, name + " output", arrow=True)
chip(tw, cx + 2.11, CY + 0.6, 0.64, 0.76, "÷ own\npeak", TW_TEAL, WHITE, size=9, name="Normalisation")

# 3 Slicers: the decision, and the chain behind each slicer
cx = 6.61
chip(tw, cx + 0.15, CY + 0.58, CW - 0.3, 0.36, "mark − g × space > 0  →  1", WHITE, DARK, size=10.5,
     name="Slicer decision")
lx = cx + 0.12
for j, (text, w, fill) in enumerate((("gain g", 0.62, TW_TEAL), ("bit clock", 0.72, TW_DARK), ("HDLC, FCS", 0.84, TW_DARK))):
    chip(tw, lx, CY + 1.06, w, 0.32, text, fill, WHITE, size=9, name=f"Slicer chain {j + 1}")
    if j < 2:
        tw_line(lx + w + 0.01, CY + 1.22, lx + w + 0.13, CY + 1.22, f"Slicer chain arrow {j + 1}", arrow=True)
    lx += w + 0.15
textbox(tw, cx + 0.1, CY + 1.4, CW - 0.2, 0.24, "nine of these on each of two paths", size=9, color=GREY_TXT,
        align=PP_ALIGN.CENTER, name="Slicer count")

# Example: which slicers decoded the twisted telemetry packet of 17:47
card(tw, 0.55, 4.05, 8.93, 0.95, "Example card")
lines_box(tw, 0.68, 4.12, 2.35, 0.8, [("Example, 17:47 recording", 10.5, True, DARK, None),
                                     ("VK2RHR-1 telemetry, with the 2200 Hz tone 5 dB weaker", 9.5, False, GREY_TXT, None)],
          "Example label")
gains = ["−3", "−1.5", "0", "+1.5", "+3", "+4.5", "+6", "+7.5", "+9"]
for j, g in enumerate(gains):
    ok = g in ("+1.5", "+3")
    chip(tw, 3.12 + j * 0.7, 4.14, 0.62, 0.38, g + " dB", TW_TEAL if ok else WHITE, WHITE if ok else GREY,
         size=9, bold=ok, name=f"Slicer {g} dB")
tw_caption(3.1, 4.56, 6.26, 0.4, "Space gain of each slicer. The frame was decoded only by the +1.5 and +3 dB slicers, "
           "whereas the 0 dB slicer of a single-slicer decoder failed.", "Example caption", size=9.5, top=False)
set_notes(tw, "The slide explains the three ideas behind the decoder of the previous slide. An APRS signal carries its "
    "bits as two audio tones, 1200 Hz for mark and 2200 Hz for space, and an FM transmitter normally emphasises the higher "
    "tone while the receiver removes that emphasis again. The two steps seldom match exactly, and a handheld or a "
    "digipeater may omit one of them, so that the tones arrive at different levels. This difference is called twist, and "
    "a decoder that simply compares the two tones misreads many bits when it is large. The tones are measured by "
    "correlation, in which the audio is multiplied by a 1200 Hz and a 2200 Hz reference over a window of 1.125 ms, "
    "slightly longer than one bit of 0.833 ms, and the strength of each tone over that window is obtained. Each strength "
    "is then divided by its own peak, which decays slowly, so that both tones are brought to a similar scale and most of "
    "the twist is removed. The remainder is handled by nine slicers, which compare the mark strength with the space "
    "strength multiplied by a gain between minus 3 and plus 9 dB. The range extends further on the positive side because "
    "a weak space tone is the more common case. Each slicer drives its own bit clock and its own HDLC decoder, and a frame "
    "is accepted from whichever slicer first yields a valid frame check sequence. The example comes from the telemetry "
    "frame recorded at 17:47, whose 2200 Hz tone was about 5 dB weaker than its 1200 Hz tone. After normalisation only "
    "the slicers at plus 1.5 and plus 3 dB decoded it, and the 0 dB slicer, which corresponds to a decoder with a single "
    "slicer, did not. The results are taken from the Python model of the Swift receiver, run on both paths.")


# ---- Decoder evaluation (extra slide, moved after the APRS decoder)
ev = slides[30]
prepare_content(ev, "Software", "APRS Decoder Evaluation",
                "The decoder was compared with Dire Wolf on six recordings made from the IC-705 on 145.175 MHz.")
rows = [("Recording", "Station", "Packets", "Dire Wolf", "Dire Wolf, 1-bit fix", "WaveDeck"),
        ("17:01", "none, noise only", "0", "0", "0", "0"),
        ("17:15", "VK2RAG-1", "1", "1", "1", "1"),
        ("17:37", "VK2RHR-1, weak", "2", "2", "2", "2"),
        ("17:47", "VK2RHR-1, twisted tones", "1", "0", "1", "1"),
        ("19:52", "VK2UNI-1, weak", "1", "0", "0", "0"),
        ("19:58", "VK2UNI-1, weak", "1", "0", "0", "0"),
        ("Total", "", "6", "3", "4", "4")]
widths = [1.1, 2.6, 1.05, 1.2, 1.73, 1.1]
gf = ev.shapes.add_table(len(rows), len(widths), Inches(0.61), Inches(1.38), Inches(sum(widths)), Inches(0.3 * len(rows)))
gf.name = "Evaluation table"
tbl = gf.table
tblPr = tbl._tbl.tblPr
for attr in ("bandRow", "firstRow"):
    tblPr.set(attr, "0")
for ci, wv in enumerate(widths):
    tbl.columns[ci].width = Inches(wv)
NAVY = RGBColor(0x1A, 0x34, 0x5E); MIST = RGBColor(0xF2, 0xF2, 0xF2)
for ri, row in enumerate(rows):
    tbl.rows[ri].height = Inches(0.3)
    for ci, val in enumerate(row):
        cell = tbl.cell(ri, ci)
        cell.text = val
        cell.margin_left = cell.margin_right = Inches(0.08)
        cell.margin_top = cell.margin_bottom = Inches(0.02)
        cell.vertical_anchor = MSO_ANCHOR.MIDDLE
        para = cell.text_frame.paragraphs[0]
        para.alignment = PP_ALIGN.LEFT if ci < 2 else PP_ALIGN.CENTER
        run = para.runs[0] if para.runs else para.add_run()
        run.font.size = Pt(10.5)
        head, total = ri == 0, ri == len(rows) - 1
        run.font.bold = head or total or (ci == 5 and ri > 0)
        run.font.color.rgb = WHITE if head else (OCHRE if ci == 5 and ri > 0 else RGBColor(0, 0, 0))
        cell.fill.solid()
        cell.fill.fore_color.rgb = NAVY if head else (MIST if ri % 2 == 0 or total else WHITE)
textbox(ev, 0.61, 3.9, 8.78, 0.6,
        "Both VK2UNI-1 packets had clean preambles, but their data were too weak for any decoder. A strong local packet "
        "was decoded by both. WaveDeck results are from a Python model of the Swift receiver.",
        size=10, color=GREY_TXT, name="Evaluation note")
set_notes(ev, "The decoder was compared with Dire Wolf, the software TNC written by John Langner, WB2OSZ, which is widely "
    "regarded as the reference for sound-card packet decoding. Its atest program, which decodes recorded audio, was built "
    "from the current source and run with its default 1200 baud demodulator, E+, which itself uses multiple slicers, "
    "both without and with the repair of single-bit errors. Six recordings made through WaveDeck from the IC-705 on the "
    "Australian APRS frequency were used, at 8 and 16 kHz. Without bit repair Dire Wolf decoded three of the six packets, "
    "and with it four. WaveDeck decoded the same four without any repair, including the telemetry frame whose 2200 Hz "
    "tone was 5 dB weaker than its 1200 Hz tone, which Dire Wolf recovered only by repairing a bit. Neither decoder "
    "recovered the two packets from VK2UNI-1, not even when Dire Wolf was allowed to alter up to four bits or given each "
    "of its other demodulators. In both, a preamble of about 0.8 s arrived cleanly, but during their data the tones "
    "stood only a few decibels above the noise, against about 6 to 7 dB in the packets that were decoded. A strong "
    "packet from a nearby handheld, recorded later, was decoded by both without difficulty, so the failures are "
    "attributed to weak signals rather than to the receivers. Six "
    "recordings are too few to rank the two decoders, and the longer comparison of the next slide serves that purpose. The WaveDeck "
    "figures were obtained with a Python model that follows the Swift receiver step by step, and the three recordings "
    "kept among the unit tests check the Swift code itself. Dire Wolf is distributed under the GNU General Public "
    "License and was only run for comparison, none of its code being used in WaveDeck.")

# ---- Decoder benchmark on the WA8LMF TNC Test CD (extra slide, moved after the evaluation)
bm = slides[34]
prepare_content(bm, "Software", "APRS Decoder Benchmark",
                "Tracks 1 and 2 of the WA8LMF TNC Test CD were decoded at the two sampling rates of the IC-705.")
bcd = CategoryChartData()
bcd.categories = ["Track 1, 16 kHz", "Track 1, 8 kHz", "Track 2, 16 kHz", "Track 2, 8 kHz"]
bcd.add_series("Dire Wolf, default", (1002, 978, 980, 923))
bcd.add_series("Dire Wolf, A+", (1015, 1008, 996, 986))
bcd.add_series("WaveDeck", (994, 991, 985, 985))
gf = bm.shapes.add_chart(XL_CHART_TYPE.COLUMN_CLUSTERED, Inches(0.55), Inches(1.32), Inches(5.95), Inches(3.3), bcd)
gf.name = "Benchmark chart"
ch = gf.chart
ch.has_title = True
ch.chart_title.text_frame.text = "Frames decoded"
tr = ch.chart_title.text_frame.paragraphs[0].runs[0]
tr.font.size = Pt(11); tr.font.bold = True; tr.font.name = "Arial"; tr.font.color.rgb = RGBColor(0x40, 0x40, 0x40)
ch.has_legend = True; ch.legend.include_in_layout = False
from pptx.enum.chart import XL_LEGEND_POSITION
ch.legend.position = XL_LEGEND_POSITION.BOTTOM
ch.legend.font.size = Pt(10); ch.legend.font.name = "Arial"; ch.legend.font.color.rgb = RGBColor(0x40, 0x40, 0x40)
plot = ch.plots[0]; plot.gap_width = 70; plot.overlap = -5; plot.has_data_labels = True
dl = plot.data_labels; dl.position = XL_LABEL_POSITION.OUTSIDE_END; dl.number_format = "0"; dl.number_format_is_linked = False
dl.font.size = Pt(8.5); dl.font.name = "Arial"; dl.font.color.rgb = RGBColor(0x40, 0x40, 0x40)
for ser, colour in zip(plot.series, (RGBColor(0xA6, 0xA6, 0xA6), RGBColor(0x1A, 0x34, 0x5E), OCHRE)):
    ser.format.fill.solid(); ser.format.fill.fore_color.rgb = colour
cat = ch.category_axis; cat.tick_labels.font.size = Pt(10); cat.tick_labels.font.name = "Arial"
cat.format.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF); cat.has_major_gridlines = False
val = ch.value_axis; val.minimum_scale = 900; val.maximum_scale = 1030; val.major_unit = 25
val.has_major_gridlines = True; val.major_gridlines.format.line.color.rgb = RGBColor(0xE3, 0xE3, 0xE3)
val.tick_labels.font.size = Pt(9); val.tick_labels.font.name = "Arial"
val.tick_labels.font.color.rgb = RGBColor(0x59, 0x59, 0x59); val.format.line.fill.background()
textbox(bm, 0.6, 4.62, 5.9, 0.3, "The axis starts at 900 frames, so that the differences can be seen.", size=9,
        color=GREY_TXT, name="Axis note")
callouts = [("+48", "frames added on Track 2 at 16 kHz by the slicers and the band-pass path, from 937 to 985"),
            ("0", "frames lost by WaveDeck on Track 2 from 16 to 8 kHz, against 57 for the default demodulator of Dire Wolf"),
            ("12 of 16", "frames missed on Track 2 came through one digipeater, W6SCE-10, for a reason not yet found")]
for i, (big, small) in enumerate(callouts):
    y = 1.32 + i * 1.12
    card(bm, 6.75, y, 2.69, 1.0, f"Callout card {i + 1}")
    textbox(bm, 6.88, y + 0.06, 2.45, 0.42, big, size=22, bold=True, color=OCHRE, name=f"Callout figure {i + 1}")
    textbox(bm, 6.88, y + 0.46, 2.45, 0.5, small, size=9.5, color=GREY_TXT, name=f"Callout text {i + 1}")
set_notes(bm, "A longer comparison was made with the TNC Test CD of WA8LMF, which is the usual benchmark for software "
    "TNCs. Its first two tracks hold the same 26 minutes of APRS traffic, recorded once with a flat audio response and "
    "once with the de-emphasis of a typical FM receiver, which resembles the audio of the IC-705 more closely. Each track "
    "was converted to the two rates at which the IC-705 delivers audio. Dire Wolf was run with its default demodulator "
    "and with A+, the best of its demodulators for 1200 baud, and WaveDeck with a copy of its receiver in C that follows "
    "the Swift code step by step and decodes a track in a few seconds. On the de-emphasised track at 16 kHz WaveDeck "
    "decoded 985 frames, more than the 980 of Dire Wolf with its default demodulator and 11 fewer than with A+. Sixteen "
    "frames were decoded by Dire Wolf alone and fourteen by WaveDeck alone, and twelve of the sixteen had been relayed "
    "by the digipeater W6SCE-10, of whose 188 frames about 94 per cent were decoded by WaveDeck. At 8 kHz WaveDeck lost "
    "no frames on that track and three on the flat one, whereas the default demodulator of Dire Wolf lost 57 and 24. "
    "A receiver with a single slicer and no band-pass filter decoded 937 frames from the de-emphasised track, so that the "
    "slicers and the filtered path add 48. Constants tuned to the flat track lost frames on the other, and none were "
    "changed. The copy in C and a script that repeats the comparison are kept in the folder aprs-tests.")

# ---- APRS beacon on the air (extra slide, moved after the decoder evaluation)
bc = slides[31]
prepare_content(bc, "Software", "APRS Beacon on the Air",
                "A WaveDeck beacon was carried by a digipeater to the APRS network and reported by aprs.fi.")
img_w = 7.6; img_h = img_w * 508 / 1608
ix = (10 - img_w) / 2
card(bc, ix - 0.08, 1.32, img_w + 0.16, img_h + 0.16, "Screenshot card")
pic = bc.shapes.add_picture("aprsfi.png", Inches(ix), Inches(1.4), Inches(img_w), Inches(img_h))
pic.name = "aprs.fi station page"
facts = [("APZWDK", "experimental destination"), ("WIDE1-1, WIDE2-1", "recommended path"),
         ("VK2AMW-3", "digipeater and iGate (qAR)")]
for i, (big, small) in enumerate(facts):
    x = 0.61 + i * 2.96
    card(bc, x, 4.0, 2.86, 0.62, f"Fact {i + 1}")
    textbox(bc, x + 0.12, 4.03, 2.65, 0.3, big, size=13, bold=True, color=OCHRE, name=f"Fact {i + 1} value")
    textbox(bc, x + 0.12, 4.32, 2.65, 0.26, small, size=9.5, color=GREY_TXT, name=f"Fact {i + 1} label")
set_notes(bc, "The station page of aprs.fi is shown for a position beacon sent by WaveDeck on 14 December 2026 at 20:15 "
    "Australian Eastern Daylight Time, with the comment WaveDeck. The beacon was received by the VK2AMW-3 digipeater, "
    "and the qAR element of the path shows that it was heard on the air by an iGate and passed to the APRS Internet "
    "System, from which aprs.fi collects reports. The destination APZWDK lies in the APZ range reserved for experimental "
    "software, which aprs.fi reports as Experimental, and the path WIDE1-1, WIDE2-1 is the one recommended for fixed and "
    "mobile stations, which aprs.fi marks as a good path. The position shown is not that of the station, since a nearby "
    "position offshore was entered deliberately for the test so that no address would be published. The beacon was "
    "transmitted with the radio keyed by WaveDeck over Wi-Fi, after the channel had been found clear, which confirms "
    "the whole transmit chain from the APRS encoder to the radio.")


# ---- Packet window screenshot and an aprs.fi report (extra slide, moved after Packet Radio and APRS)
pw = slides[32]
prepare_content(pw, "Software", "APRS Received and Sent",
                "Packets heard on the air are decoded by WaveDeck, and its own beacon reaches the APRS network.")
rx_w = 5.55; rx_h = rx_w * 871 / 1907                 # fig16-packet-window.png
tx_w = 3.0; tx_h = tx_w * 381 / 889
top = 1.72
for x, w, tag, caption in [(0.61, rx_w, "RX", "Received and decoded in the Packet window"),
                           (0.61 + rx_w + 0.23, tx_w, "TX", "WaveDeck beacon on aprs.fi")]:
    chip(pw, x, 1.33, 0.5, 0.28, tag, OCHRE, WHITE, size=11, name=f"{tag} label")
    textbox(pw, x + 0.58, 1.33, w - 0.58, 0.28, caption, size=10.5, bold=True, name=f"{tag} caption")
card(pw, 0.61 - 0.05, top - 0.05, rx_w + 0.1, rx_h + 0.1, "RX card")
rx = pw.shapes.add_picture("packetwin.png", Inches(0.61), Inches(top), Inches(rx_w), Inches(rx_h))
rx.name = "Main and Packet windows"
tx_x = 0.61 + rx_w + 0.23
card(pw, tx_x - 0.05, top - 0.05, tx_w + 0.1, tx_h + 0.1, "TX card")
tx = pw.shapes.add_picture("txpopup.png", Inches(tx_x), Inches(top), Inches(tx_w), Inches(tx_h))
tx.name = "aprs.fi report of a WaveDeck beacon"
note = textbox(pw, tx_x, top + tx_h + 0.15, tx_w, 1.0,
        "Sent to APZWDK, the experimental destination used by WaveDeck, by the path WIDE1-1, WIDE2-1, "
        "and passed to the APRS network by VK2AMW-3 (qAR). The map and position are omitted.",
        size=9.5, color=GREY_TXT, name="TX note")
note.text_frame.vertical_anchor = MSO_ANCHOR.TOP
set_notes(pw, "Reception and transmission are shown together. On the left, the main window and the Packet window "
    "are shown side by side on the Mac, as they were used on the evening of 14 December 2026. The radio is tuned to "
    "145.175 MHz, the APRS frequency in Australia, in FM with the squelch fully open, and the scope is paused on a "
    "transmission from a nearby handheld station, whose spectrum fills the middle of the display. The Packet window "
    "lists four Mic-E position reports decoded from that handheld, each with the time, the source station and the "
    "raw frame, and its top row reports that no received audio was lost on the network. The first frame carries the "
    "call sign UK2APL, entered in error in the handheld, and the later frames VK2APL. On the right, the station page "
    "of aprs.fi shows a position beacon sent by WaveDeck from VK2APL-5 at 22:48 the same evening, with the comment "
    "WaveDeck. Its destination APZWDK identifies WaveDeck as experimental software, and the path shows that it was "
    "heard by the VK2AMW-3 digipeater, which passed it to the APRS Internet System, from which aprs.fi collects "
    "reports. The map and the reported position have been cropped from the picture.")

# ---- Abbreviations: each slide's notes end with the meaning of every abbreviation on the slide or in its notes.
ABBR = {
    "AEDT": "Australian Eastern Daylight Time", "AF": "audio frequency", "AFSK": "audio frequency-shift keying",
    "AGC": "automatic gain control", "AI": "artificial intelligence", "ALC": "automatic level control",
    "APRS": "Automatic Packet Reporting System", "ATT": "attenuator", "AX.25": "Amateur X.25",
    "BCD": "binary coded decimal", "CI-V": "Icom Communications Interface V", "COMP": "speech compressor",
    "CSMA": "carrier sense multiple access", "CSQL": "digital code squelch", "CW": "continuous wave",
    "D-STAR": "Digital Smart Technologies for Amateur Radio", "DHCP": "Dynamic Host Configuration Protocol",
    "DSP": "digital signal processor", "HF": "high frequency", "LAN": "local area network", "DTCS": "digital tone coded squelch", "DUP": "duplex",
    "FCS": "frame check sequence", "FFT": "fast Fourier transform", "FM": "frequency modulation",
    "FTTH": "fibre to the home", "GPS": "Global Positioning System", "GUI": "graphical user interface",
    "HDLC": "High-Level Data Link Control", "ID": "identifier", "IP": "Internet Protocol",
    "MIT": "Massachusetts Institute of Technology", "MOD": "modulation input", "NB": "noise blanker",
    "NG": "no good", "NR": "noise reduction", "NRZI": "non-return-to-zero inverted", "OK": "accepted",
    "P.AMP": "preamplifier", "PBT": "passband tuning", "PCM": "pulse code modulation",
    "PLL": "phase-locked loop", "PTT": "push to talk", "RF": "radio frequency", "RIT": "receiver incremental tuning",
    "RX": "receive", "SNR": "signal-to-noise ratio", "SQL": "squelch", "SSB": "single sideband",
    "SWR": "standing wave ratio", "TCP": "Transmission Control Protocol", "TNC": "terminal node controller",
    "TSQL": "tone squelch", "TX": "transmit", "UDP": "User Datagram Protocol", "VFO": "variable frequency oscillator",
    "VOX": "voice-operated transmit switch", "WAV": "Waveform Audio File Format", "WLAN": "wireless local area network",
}


def slide_text(shapes):
    for sh in shapes:
        if sh.shape_type == 6:
            yield from slide_text(sh.shapes)
        if sh.has_text_frame:
            yield sh.text_frame.text
        if getattr(sh, "has_table", False) and sh.has_table:
            for row in sh.table.rows:
                for cell in row.cells:
                    yield cell.text


def abbr_found(text):
    found = []
    for a in ABBR:
        if re.search(r"(?<![\w.\-])" + re.escape(a) + r"(?![\w\-]|\.\w)", text):
            found.append(a)
    return sorted(found, key=lambda a: text.index(a) if a in text else 0)


for sl in prs.slides:
    notes = sl.notes_slide.notes_text_frame
    text = " ".join(slide_text(sl.shapes)) + " " + notes.text
    found = abbr_found(text)
    if not found:
        continue
    items = [f"{a} ({ABBR[a]})" for a in found]
    joined = items[0] if len(items) == 1 else ", ".join(items[:-1]) + " and " + items[-1]
    para = notes.add_paragraph()
    para.text = ("The abbreviation used is " if len(items) == 1 else "The abbreviations used are ") + joined + "."

# Shapes added with python-pptx carry a theme style that adds a shadow; the template uses none.
for sl in prs.slides:
    for sp in sl.shapes._spTree.iter(P + "sp"):
        style = sp.find(P + "style")
        if style is not None:
            sp.remove(style)

P14 = "{http://schemas.microsoft.com/office/powerpoint/2010/main}"


def move_slide(src, dst):
    """Move the slide at position src to position dst, in the slide list and in its section."""
    lst = prs.slides._sldIdLst
    el = list(lst)[src]; lst.remove(el); lst.insert(dst, el)
    sid, prev = el.get("id"), list(lst)[dst - 1].get("id")
    for sec_ids in prs.part._element.iter(P14 + "sldIdLst"):
        mine = [k for k in sec_ids if k.get("id") == sid]
        if mine:
            sec_ids.remove(mine[0])
            for i, k in enumerate(list(sec_ids)):
                if k.get("id") == prev:
                    sec_ids.insert(i + 1, mine[0]); break


move_slide(25, 6)   # related work after the protocol stack
move_slide(26, 4)   # supported radios after the main window
move_slide(27, 20)  # packet radio after the transmit safeguards


def delete_slide(index):
    """Remove the slide at position index from the slide list and its section (clean.py drops the part)."""
    lst = prs.slides._sldIdLst
    el = list(lst)[index]; lst.remove(el)
    for sec_ids in prs.part._element.iter(P14 + "sldIdLst"):
        for k in [k for k in sec_ids if k.get("id") == el.get("id")]:
            sec_ids.remove(k)


delete_slide(21)    # the Installation section divider
move_slide(27, 23)  # installing on the iPad after installation from GitHub
move_slide(28, 21)  # APRS decoder after packet radio
move_slide(29, 22)  # decoder evaluation after the APRS decoder
move_slide(30, 23)  # APRS beacon on the air after the evaluation
move_slide(31, 21)  # packet window screenshot after packet radio
move_slide(32, 23)  # twist, correlators and slicers after the APRS decoder
move_slide(33, 25)  # decoder benchmark after the decoder evaluation

prs.save(OUT)
print("saved", OUT)
