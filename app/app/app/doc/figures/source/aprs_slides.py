"""APRS decoder slides, applied to the deck that compose_tpl.py produces.

    python3 aprs_slides.py WaveDeck-overview.pptx WaveDeck-overview.pptx

Updates the notes of "APRS Decoder" (the duplicate rule), removes "APRS Decoder Evaluation" and
"APRS Beacon on the Air", adds "APRS Decoding in RF Noise" after the benchmark
(aprs-tests/results/6-rf-sweep.csv),
rebuilds "APRS Decoder Benchmark" with the results of 15 December 2026 for Tracks 1 to 4
(aprs-tests/README.md), lists aprs-tests on "Repository Organisation", and updates the sizes on
"Implementation in Swift" for the radio controls of December 2026, marks them on "The Main Window" and
"CI-V Command Groups" and notes VOX and break-in on "Transmit Safeguards", and replaces the screenshot on "APRS Received
and Sent" with doc/figures/fig16-packet-window.png, and the main window on the title slide and
"The Main Window" with figures/source/main-window.png. Running it again gives the same deck.
"""
import copy, os, re, sys
from pptx import Presentation
from pptx.chart.data import CategoryChartData
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.util import Inches, Pt, Emu

SRC, OUT = sys.argv[1], sys.argv[2]
prs = Presentation(SRC)
P = "{http://schemas.openxmlformats.org/presentationml/2006/main}"
OCHRE = RGBColor(0xE6, 0x46, 0x26); NAVY = RGBColor(0x1A, 0x34, 0x5E); TEAL = RGBColor(0x3E, 0x8E, 0x7E)
GREY_TXT = RGBColor(0x40, 0x40, 0x40); MIST = RGBColor(0xF2, 0xF2, 0xF2)
WHITE = RGBColor(0xFF, 0xFF, 0xFF); BLACK = RGBColor(0, 0, 0)


# ---- helpers, as in compose_tpl.py ----------------------------------------------------------
def set_text(shape, text):
    tf = shape.text_frame; first = tf.paragraphs[0]
    for p in tf.paragraphs[1:]:
        p._p.getparent().remove(p._p)
    if first.runs:
        first.runs[0].text = text
        for r in first.runs[1:]:
            r._r.getparent().remove(r._r)
    else:
        first.text = text


def title_of(slide):
    for sh in slide.shapes:
        if sh.name == "Title":
            return sh.text_frame.text
    return ""


def find(title):
    for i, s in enumerate(prs.slides):
        if title_of(s) == title:
            return i, s
    raise SystemExit(f"slide not found: {title}")


def textbox(slide, x, y, w, h, text, size=10, bold=False, color=BLACK, align=PP_ALIGN.LEFT, name=None,
            anchor=MSO_ANCHOR.MIDDLE):
    tb = slide.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    if name: tb.name = name
    tf = tb.text_frame; tf.word_wrap = True
    tf.margin_left = tf.margin_right = Emu(36576); tf.margin_top = tf.margin_bottom = Emu(18288)
    tf.vertical_anchor = anchor
    p = tf.paragraphs[0]; p.alignment = align
    r = p.add_run(); r.text = text
    r.font.size = Pt(size); r.font.bold = bold; r.font.name = "Arial"; r.font.color.rgb = color
    return tb


def card(slide, x, y, w, h, name):
    c = slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(x), Inches(y), Inches(w), Inches(h))
    c.name = name; c.adjustments[0] = 0.05
    c.fill.solid(); c.fill.fore_color.rgb = MIST; c.line.fill.background()
    return c


def marker(slide, cx, cy, d, n, name, fill=OCHRE):
    s = slide.shapes.add_shape(MSO_SHAPE.OVAL, Inches(cx - d / 2), Inches(cy - d / 2), Inches(d), Inches(d))
    s.name = name; s.fill.solid(); s.fill.fore_color.rgb = fill
    s.line.color.rgb = WHITE; s.line.width = Pt(0.75)
    tf = s.text_frame; tf.margin_left = tf.margin_right = tf.margin_top = tf.margin_bottom = 0
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE; tf.word_wrap = False
    p = tf.paragraphs[0]; p.alignment = PP_ALIGN.CENTER
    r = p.add_run(); r.text = str(n)
    r.font.size = Pt(9 if str(n) < "10" or len(str(n)) < 2 else 8); r.font.bold = True; r.font.name = "Arial"; r.font.color.rgb = WHITE


def prepare_content(slide, tag, title, lead):
    keep = {"Top bar", "Section tag", "Title", "Lead"}
    for sh in list(slide.shapes):
        if sh.name not in keep:
            sh._element.getparent().remove(sh._element)
    for sh in slide.shapes:
        if sh.name == "Section tag": set_text(sh, tag)
        elif sh.name == "Title": set_text(sh, title)
        elif sh.name == "Lead": set_text(sh, lead)


def new_slide_after(model, after_index):
    """A slide with the frame (top bar, section tag, title, lead) of model, placed after after_index."""
    s = prs.slides.add_slide(model.slide_layout)
    # python-pptx names a new slide after the number of slides, which can be the name of a kept slide
    # once others have been removed; take the first name that no part of the package uses.
    from pptx.opc.packuri import PackURI
    used = {str(p.partname) for p in prs.part.package.iter_parts() if p is not s.part}
    n = 1
    while f"/ppt/slides/slide{n}.xml" in used:
        n += 1
    s.part.partname = PackURI(f"/ppt/slides/slide{n}.xml")
    for sh in list(s.shapes):
        sh._element.getparent().remove(sh._element)
    for sh in model.shapes:
        if sh.name in ("Top bar", "Section tag", "Title", "Lead"):
            s.shapes._spTree.append(copy.deepcopy(sh._element))
    lst = prs.slides._sldIdLst; el = list(lst)[-1]; lst.remove(el); lst.insert(after_index + 1, el)
    return s


def slide_for(title, model, after_index):
    """The slide with this title, cleared and moved after after_index; a new one if there is none."""
    for s in prs.slides:
        if title_of(s) == title:
            lst = prs.slides._sldIdLst
            el = [e for e in lst if prs.slides.part.related_part(e.rId) is s.part][0]
            lst.remove(el); lst.insert(after_index + 1 if after_index < len(lst) else len(lst), el)
            return s
    return new_slide_after(model, after_index)


ABBR = {
    "APRS": "Automatic Packet Reporting System", "AX.25": "Amateur X.25", "CD": "compact disc",
    "CRC": "cyclic redundancy check", "DCD": "data carrier detect", "FCS": "frame check sequence",
    "FIR": "finite impulse response", "FM": "frequency modulation", "IF": "intermediate frequency",
    "C/N": "carrier-to-noise ratio", "HDLC": "High-Level Data Link Control",
    "LSB": "least significant bit", "NRZI": "non-return-to-zero inverted", "PCM": "pulse code modulation",
    "PID": "protocol identifier", "PLL": "phase-locked loop", "SSID": "secondary station identifier",
    "TNC": "terminal node controller", "UI": "unnumbered information",
}



def set_body(slide, text, add_abbreviations=()):
    """Replaces the first paragraph of the notes and keeps the slide's own list of abbreviations,
    adding any of `add_abbreviations` ("VOX (voice-operated transmit switch)") that it lacks."""
    paras = slide.notes_slide.notes_text_frame.paragraphs
    first = paras[0]
    first.runs[0].text = text
    for r in first.runs[1:]:
        r._r.getparent().remove(r._r)
    last = paras[-1]
    if len(paras) < 2 or not last.text.startswith("The abbreviation"):
        return
    items = re.findall(r"[^,]+? \([^)]*\)", re.sub(r"^The abbreviations? used (?:is|are) ", "", last.text.rstrip(".")))
    items = [i.strip().removeprefix("and ").strip() for i in items]
    for extra in add_abbreviations:
        if not any(i.startswith(extra.split(" (")[0] + " (") for i in items):
            items.append(extra)
    joined = items[0] if len(items) == 1 else ", ".join(items[:-1]) + " and " + items[-1]
    last.runs[0].text = ("The abbreviation used is " if len(items) == 1 else "The abbreviations used are ") + joined + "."
    for r in last.runs[1:]:
        r._r.getparent().remove(r._r)

def set_notes(slide, text):
    """Notes, followed (as on every slide of the deck) by the meaning of each abbreviation used."""
    words = text + " " + " ".join(sh.text_frame.text for sh in slide.shapes if sh.has_text_frame)
    for sh in slide.shapes:
        if getattr(sh, "has_table", False) and sh.has_table:
            words += " " + " ".join(c.text for row in sh.table.rows for c in row.cells)
    found = [a for a in ABBR if re.search(r"(?<![\w.\-])" + re.escape(a) + r"(?![\w\-]|\.\w)", words)]
    found.sort(key=lambda a: words.index(a))
    tf = slide.notes_slide.notes_text_frame; tf.text = text
    if found:
        items = [f"{a} ({ABBR[a]})" for a in found]
        joined = items[0] if len(items) == 1 else ", ".join(items[:-1]) + " and " + items[-1]
        tf.add_paragraph().text = ("The abbreviation used is " if len(items) == 1 else "The abbreviations used are ") + joined + "."


# ---- APRS Decoder: the duplicate rule in the notes -------------------------------------------
_, dec = find("APRS Decoder")
notes = dec.notes_slide.notes_text_frame.paragraphs[0].text
notes = notes.replace("A frame found by several slicers within 2 s is reported once.",
                      "A frame found by several slicers is reported once, but only if the copies end within half the "
                      "length of the frame, so that a frame that a station sends twice in a row is reported twice.")
set_notes(dec, notes)

# ---- Slides that are not shown: the IC-705 evaluation (and, from earlier versions of this script,
# the algorithm and missed-frame slides). clean.py, or any save that drops unreferenced parts, removes them.
for t in ("APRS Decode Algorithm", "APRS Decoder Evaluation", "Missed Frames and Repair", "APRS Beacon on the Air"):
    for s_ in list(prs.slides):
        if title_of(s_) == t:
            lst = prs.slides._sldIdLst
            for el in list(lst):
                if prs.slides.part.related_part(el.rId) is s_.part:
                    lst.remove(el); prs.part.drop_rel(el.rId)

# ---- APRS Decoder Benchmark: Tracks 1 to 4, Dire Wolf A+ and WaveDeck ------------------------
from pptx.chart.data import CategoryChartData
from pptx.enum.chart import XL_CHART_TYPE, XL_LABEL_POSITION, XL_LEGEND_POSITION
_, bm = find("APRS Decoder Benchmark")
prepare_content(bm, "Software", "APRS Decoder Benchmark",
                "With repair, WaveDeck leads Dire Wolf on Track 2, ties on 3 and 4, and trails on Track 1 at 16 kHz.")
GREY = RGBColor(0xA6, 0xA6, 0xA6)


def bench_chart(x, w, title, cats, series, lo, hi, step, name, legend):
    cd = CategoryChartData(); cd.categories = cats
    for label, values in series:
        cd.add_series(label, values)
    gf = bm.shapes.add_chart(XL_CHART_TYPE.COLUMN_CLUSTERED, Inches(x), Inches(1.32), Inches(w), Inches(2.75), cd)
    gf.name = name; ch = gf.chart
    ch.has_title = True; ch.chart_title.text_frame.text = title
    tr = ch.chart_title.text_frame.paragraphs[0].runs[0]
    tr.font.size = Pt(11); tr.font.bold = True; tr.font.name = "Arial"; tr.font.color.rgb = GREY_TXT
    ch.has_legend = legend
    if legend:
        ch.legend.include_in_layout = False; ch.legend.position = XL_LEGEND_POSITION.BOTTOM
        ch.legend.font.size = Pt(10); ch.legend.font.name = "Arial"; ch.legend.font.color.rgb = GREY_TXT
    plot = ch.plots[0]; plot.gap_width = 60; plot.overlap = -5; plot.has_data_labels = True
    dl = plot.data_labels; dl.position = XL_LABEL_POSITION.OUTSIDE_END; dl.number_format = "0"
    dl.number_format_is_linked = False
    dl.font.size = Pt(7.5); dl.font.name = "Arial"; dl.font.color.rgb = GREY_TXT
    for ser, colour in zip(plot.series, (GREY, NAVY, OCHRE)):
        ser.format.fill.solid(); ser.format.fill.fore_color.rgb = colour
    cat = ch.category_axis; cat.tick_labels.font.size = Pt(9.5); cat.tick_labels.font.name = "Arial"
    cat.format.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF); cat.has_major_gridlines = False
    val = ch.value_axis; val.minimum_scale = lo; val.maximum_scale = hi; val.major_unit = step
    val.has_major_gridlines = True; val.major_gridlines.format.line.color.rgb = RGBColor(0xE3, 0xE3, 0xE3)
    val.tick_labels.font.size = Pt(9); val.tick_labels.font.name = "Arial"
    val.tick_labels.font.color.rgb = RGBColor(0x59, 0x59, 0x59); val.format.line.fill.background()


bench_chart(0.55, 5.35, "Tracks 1 and 2, Los Angeles traffic",
            ["Track 1\n16 kHz", "Track 1\n8 kHz", "Track 2\n16 kHz", "Track 2\n8 kHz"],
            [("Dire Wolf A+", (1015, 1008, 996, 986)), ("Dire Wolf A+, 1-bit repair", (1032, 1024, 1014, 1004)),
             ("WaveDeck", (1024, 1026, 1019, 1015))], 960, 1045, 20, "Benchmark chart", True)
bench_chart(6.05, 3.4, "Tracks 3 and 4",
            ["Track 3\n16 kHz", "Track 3\n8 kHz", "Track 4\n16 kHz", "Track 4\n8 kHz"],
            [("Dire Wolf A+", (100, 100, 108, 105)), ("Dire Wolf A+, 1-bit repair", (100, 100, 111, 110)),
             ("WaveDeck", (100, 100, 110, 110))], 90, 115, 5, "Benchmark chart, Tracks 3 and 4", False)
textbox(bm, 6.1, 4.05, 3.35, 0.2, "Axes start at 960 and 90 frames.",
        size=8.5, color=GREY_TXT, name="Axis note")
CALLOUTS = [("+20", "frames per track restored by the new rule for duplicates"),
            ("+10 to +14", "frames per file on Tracks 1 and 2 from repairing one or two tones"),
            ("202 / 207", "repaired frames confirmed by Dire Wolf, another copy or a checksum")]
for i, (big, small) in enumerate(CALLOUTS):
    x = 0.55 + i * 3.0
    card(bm, x, 4.3, 2.9, 0.7, f"Callout card {i + 1}")
    textbox(bm, x + 0.1, 4.34, 1.25, 0.62, big, size=16, bold=True, color=OCHRE, name=f"Callout figure {i + 1}")
    textbox(bm, x + 1.35, 4.34, 1.47, 0.62, small, size=8.5, color=GREY_TXT, name=f"Callout text {i + 1}")
src = textbox(bm, 0.55, 5.05, 6.0, 0.24, "Source: WA8LMF TNC Test CD, ", size=9, color=GREY_TXT, name="Source")
link = src.text_frame.paragraphs[0].add_run(); link.text = "wa8lmf.net/TNCtest"
link.font.size = Pt(9); link.font.name = "Arial"; link.font.color.rgb = OCHRE
link.hyperlink.address = "http://wa8lmf.net/TNCtest/"
set_notes(bm, "The receiver was compared with Dire Wolf 1.8.2 on the TNC Test CD of WA8LMF, the usual benchmark for "
    "software TNCs, with its demodulator A+, the best of those it offers for 1200 baud, both without and with its "
    "repair of single-bit errors. Track 1 holds 26 minutes of APRS traffic at rush hour in Los Angeles, taken from "
    "the discriminator of the receiver, and Track 2 the same audio with the de-emphasis of a receiver's speaker "
    "output. Track 3 holds one packet repeated 100 times, which every decoder decoded in full, and Track 4 a mobile "
    "station beaconing as it drove 8 to 10 miles from the receiver. Each track was converted to the two rates at "
    "which the IC-705 delivers audio, and WaveDeck was run as a copy of its receiver in C that follows the Swift code "
    "step by step. When a frame that followed a preamble fails its check, WaveDeck now inverts one or two of its least "
    "reliable tone decisions, 78 attempts at most, and keeps the result if the check passes, the addresses are call "
    "signs and the frame is an APRS frame. That added 10 to 14 frames per file on Tracks 1 and 2 and 5 to 7 on Track "
    "4. WaveDeck is then ahead of Dire Wolf with repair by 5 and 11 frames on Track 2, by 2 frames on Track 1 at 8 kHz, "
    "level on Tracks 3 and 4 within one frame, and 8 frames behind on Track 1 at 16 kHz. Of 207 frames repaired on the "
    "six files, 202 were confirmed, by Dire Wolf, by the same text decoded elsewhere or by an NMEA checksum, four of "
    "the other five are one frame repaired to the same bytes from four versions of the audio, and no frame was "
    "produced from 30 minutes of noise. About 20 frames on each of Tracks 1 and 2 had been lost earlier by the rule "
    "that merged equal frames within 2 s, 17 of them relayed by the digipeater W6SCE-10, which sends each frame twice; "
    "the rule now merges only copies that end within half a frame of each other. The programs, scripts and results "
    "are kept in the folder aprs-tests of the repository, and the CD can be downloaded from wa8lmf.net/TNCtest.")

# ---- APRS Decoding in RF Noise (after the benchmark): aprs-tests/results/6-rf-sweep.csv -----------
import csv
from collections import defaultdict
from pptx.enum.dml import MSO_LINE_DASH_STYLE
from pptx.enum.chart import XL_MARKER_STYLE, XL_TICK_LABEL_POSITION
RF_CSV = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "aprs-tests", "results", "6-rf-sweep.csv")
bm_i, bm = find("APRS Decoder Benchmark")
rfs = slide_for("APRS Decoding in RF Noise", dec, bm_i)
prepare_content(rfs, "Software", "APRS Decoding in RF Noise",
                "Through a simulated FM link, WaveDeck needs 0.7 dB less signal than Dire Wolf A+.")
found, trials = defaultdict(lambda: defaultdict(int)), defaultdict(int)
RF_NAMES = ["Dire Wolf A+", "Dire Wolf A+ -F 1", "WaveDeck, no repair", "WaveDeck"]
for row in csv.DictReader(open(RF_CSV)):
    lv = float(row["cnr_db"]); trials[lv] += 1
    for n in RF_NAMES:
        found[n][lv] += int(row[f"{n} found"])
levels = sorted((l for l in trials if l >= 5), reverse=True)
cd = CategoryChartData()
cd.categories = [f"{l:g}" for l in levels]
labels = {"Dire Wolf A+": "Dire Wolf A+", "Dire Wolf A+ -F 1": "Dire Wolf A+, 1-bit repair",
          "WaveDeck, no repair": "WaveDeck without repair", "WaveDeck": "WaveDeck"}
for n in RF_NAMES:
    cd.add_series(labels[n], [round(100 * found[n][l] / (10 * trials[l]), 1) for l in levels])
gf = rfs.shapes.add_chart(XL_CHART_TYPE.LINE_MARKERS, Inches(0.55), Inches(1.32), Inches(6.05), Inches(3.45), cd)
gf.name = "RF noise chart"; ch = gf.chart
ch.has_legend = True; ch.legend.position = XL_LEGEND_POSITION.BOTTOM; ch.legend.include_in_layout = False
ch.legend.font.size = Pt(9.5); ch.legend.font.name = "Arial"; ch.legend.font.color.rgb = GREY_TXT
STY = {0: (GREY, False, XL_MARKER_STYLE.CIRCLE), 1: (NAVY, False, XL_MARKER_STYLE.SQUARE),
       2: (OCHRE, True, XL_MARKER_STYLE.TRIANGLE), 3: (OCHRE, False, XL_MARKER_STYLE.DIAMOND)}
for k, ser in enumerate(ch.plots[0].series):
    colour, dashed, mark = STY[k]
    ser.smooth = False
    ser.format.line.color.rgb = colour; ser.format.line.width = Pt(2.25 if k == 3 else 1.5)
    if dashed:
        ser.format.line.dash_style = MSO_LINE_DASH_STYLE.DASH
    ser.marker.style = mark; ser.marker.size = 5
    ser.marker.format.fill.solid(); ser.marker.format.fill.fore_color.rgb = colour
    ser.marker.format.line.color.rgb = colour
cat = ch.category_axis; cat.tick_labels.font.size = Pt(9); cat.tick_labels.font.name = "Arial"
cat.tick_labels.font.color.rgb = RGBColor(0x59, 0x59, 0x59); cat.format.line.color.rgb = RGBColor(0xBF, 0xBF, 0xBF)
cat.has_title = True; cat.axis_title.text_frame.text = "C/N in a 12 kHz IF bandwidth (dB)"
r_ = cat.axis_title.text_frame.paragraphs[0].runs[0]; r_.font.size = Pt(9.5); r_.font.bold = False
r_.font.name = "Arial"; r_.font.color.rgb = GREY_TXT
val = ch.value_axis; val.minimum_scale = 0; val.maximum_scale = 100; val.major_unit = 20
val.has_major_gridlines = True; val.major_gridlines.format.line.color.rgb = RGBColor(0xE3, 0xE3, 0xE3)
val.tick_labels.font.size = Pt(9); val.tick_labels.font.name = "Arial"; val.tick_labels.number_format = '0"%"'
val.tick_labels.number_format_is_linked = False
val.tick_labels.font.color.rgb = RGBColor(0x59, 0x59, 0x59); val.format.line.fill.background()
textbox(rfs, 0.55, 4.82, 6.05, 0.4, "Ten recorded packets, pre-emphasised, at 3 kHz deviation, with RF noise, a "
        "discriminator and de-emphasis; 400 packets per point. 7 dB C/N is about −121 dBm for a 5 dB noise figure.",
        size=8.5, color=GREY_TXT, name="Method note", anchor=MSO_ANCHOR.TOP)
RF_CALLS = [("7.2 dB", "C/N at which WaveDeck decodes half the packets; Dire Wolf A+ needs 7.9 dB"),
            ("98% / 95%", "decoded at 10 dB, WaveDeck and Dire Wolf with its repair"),
            ("2 / 6", "false frames in 8,400 packets, WaveDeck and Dire Wolf with its repair")]
for i, (big, small) in enumerate(RF_CALLS):
    y = 1.38 + i * 1.15
    card(rfs, 6.8, y, 2.65, 1.02, f"Callout card {i + 1}")
    textbox(rfs, 6.93, y + 0.06, 2.4, 0.42, big, size=22, bold=True, color=OCHRE, name=f"Callout figure {i + 1}")
    textbox(rfs, 6.93, y + 0.47, 2.4, 0.5, small, size=9.5, color=GREY_TXT, name=f"Callout text {i + 1}")
set_notes(rfs, "To compare the decoders on weak signals, the ten packets of the recording among the unit tests were "
    "sent through a simulated FM link. The recorded audio was pre-emphasised again and modulated a carrier with a "
    "peak deviation of 3 kHz for as long as each station had transmitted, white noise was added at a chosen "
    "carrier-to-noise ratio in an IF bandwidth of 12 kHz, and the signal was demodulated by a discriminator, "
    "de-emphasised and delivered at 16 kHz, as by the radio. Without noise the link returns the recorded audio, so "
    "every decoder starts from what it decoded from the radio. Forty sets of noise were drawn at each ratio, giving "
    "400 packets per point, and only frames identical to those of the clean recording were counted. Because of the "
    "FM threshold, every decoder passes from nearly all packets to almost none within about 4 dB. WaveDeck decoded "
    "half of the packets at about 7.2 dB, Dire Wolf with A+ and its repair of single bits at 7.3 dB, Dire Wolf with "
    "A+ alone at 7.9 dB, and WaveDeck without repair at 8.0 dB, so the advantage of about 0.7 dB over A+ comes from "
    "repair: near the threshold the noise arrives as clicks that upset every slicer at once. Above the threshold "
    "WaveDeck decoded 98 per cent of the packets at 10 dB, against 95 per cent for Dire Wolf with repair. In 8,400 "
    "packets WaveDeck produced two false frames and Dire Wolf with repair six, all below 9 dB. A ratio of 7 dB "
    "corresponds to about minus 121 dBm at the antenna if the receiver noise figure is 5 dB, which is assumed. The "
    "simulation has no fading and does not reproduce the IF filter of the IC-705, so it compares the decoders rather "
    "than predicting the range of a station. The script is aprs-tests/scripts/rf_sweep.py.")

# ---- Repository Organisation: the aprs-tests folder ------------------------------------------
_, repo = find("Repository Organisation")
for sh in repo.shapes:
    if sh.name == "Folder group 4 text":
        tf = sh.text_frame
        if "aprs-tests" not in tf.text:
            proto = tf.paragraphs[1]._p
            new = copy.deepcopy(proto); tf.paragraphs[0]._p.addnext(new)
            runs = tf.paragraphs[1].runs
            runs[0].text = "aprs-tests"; runs[1].text = "   APRS decoder tests, results"
    if sh.name == "Lead":
        pass
notes = repo.notes_slide.notes_text_frame.paragraphs[0].text
if "aprs-tests" not in notes:
    notes += (" The folder aprs-tests holds the programs and scripts with which the APRS decoder was compared with Dire "
              "Wolf, among them a copy of the receiver in C, together with their results.")
    set_notes(repo, notes)

# ---- Implementation in Swift: sizes after the radio controls of December 2026 were added
# (8,550 lines of code in 73 files, 89 tests; lines of code by layer, comments and blank lines left out)
_, im = find("Implementation in Swift")
for sh in im.shapes:
    if sh.name == "Stat 1 value": set_text(sh, "8,550")
    if sh.name == "Stat 2 value": set_text(sh, "73")
    if sh.name == "Stat 3 value": set_text(sh, "89")
    if sh.name == "Code per layer":
        old = sh.chart.plots[0]
        labels = [str(c) for c in old.categories]
        sizes = {"Graphical interface": 4474, "Transport": 1285, "Radio control": 1147, "CI-V codec": 863,
                 "Packet (TNC)": 751}
        vals = [sizes.get(label, v) for label, v in zip(labels, old.series[0].values)]
        cd = CategoryChartData(); cd.categories = labels
        cd.add_series(old.series[0].name, vals); sh.chart.replace_data(cd)
para = im.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
for a, b in (("about 9,350 lines", "about 11,100 lines"), ("about 9,500 lines", "about 11,100 lines"),
             ("in 68 files", "in 73 files"),
             ("about 7,200 are code", "about 8,550 are code"), ("about 7,300 are code", "about 8,550 are code"),
             ("some 165 types", "some 190 types"),
             ("while the codec layer is the smallest because it consists only of pure functions",
              "while the codec layer, though larger than the packet layer, consists only of pure functions"),
             ("Eighty unit tests cover the codec,", "Eighty-nine unit tests cover the codec,")):
    notes = notes.replace(a, b)
set_notes(im, notes)

# ---- Radio controls added in December 2026: VFO and split, memories and band stacking, receiver DSP,
# CW keyer, transmit audio, supply meters and the radio's GPS for beacons.
_, cg = find("CI-V Command Groups")
for sh in cg.shapes:
    if sh.name in ("Group 2 codes", "Group 3 codes", "Group 4 codes"):
        sh.fill.solid(); sh.fill.fore_color.rgb = OCHRE
para = cg.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
notes = notes.replace("Further commands for D-STAR and GPS data are documented in the reference guide but are omitted "
                      "here.",
                      "Of the GPS commands, 23 00 is used to read the position of the radio for APRS beacons. Further "
                      "commands for D-STAR and GPS are documented in the reference guide but are omitted here.")
set_body(cg, notes)

_, ts = find("Transmit Safeguards")
para = ts.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
if "VOX or break-in" not in notes:
    notes += (" The safeguards cover transmission keyed by the application. With VOX or break-in switched on, the "
              "radio keys itself, and those transmissions are not limited by the application.")
set_body(ts, notes, ("VOX (voice-operated transmit switch)",))

# ---- APRS Received and Sent: the screenshot of 15 December 2026 (doc/figures/fig16-packet-window.png)
FIG16 = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "fig16-packet-window.png")
_, pw = find("APRS Received and Sent")
for sh in list(pw.shapes):
    if sh.name == "Main and Packet windows":
        el = sh._element; parent = el.getparent(); index = parent.index(el)
        rid = el.blipFill.blip.rEmbed; descr = el.nvPicPr.cNvPr.get("descr")
        pic = pw.shapes.add_picture(FIG16, sh.left, sh.top, sh.width)          # height from the image
        pic.name = "Main and Packet windows"
        pic._element.nvPicPr.cNvPr.set("descr", "WaveDeck's main window and Packet window on the Mac, with twelve "
                                       "APRS frames from eight stations decoded on 145.175 MHz")
        parent.remove(pic._element); parent.insert(index, pic._element)
        parent.remove(el)
        if rid != pic._element.blipFill.blip.rEmbed:      # the same image again keeps its relationship
            pw.part.drop_rel(rid)
        for c in pw.shapes:
            if c.name == "RX card":
                c.height = pic.height + Inches(0.1)
notes = pw.notes_slide.notes_text_frame.paragraphs[0].text
tail = notes[notes.index("On the right, the station page of aprs.fi"):]
tail = tail.replace("at 22:48 the same evening", "at 22:48 on 14 December 2026")
set_notes(pw, "Reception and transmission are shown together. On the left, the main window and the Packet window are "
    "shown side by side on the Mac. The radio is tuned to 145.175 MHz, the APRS frequency in Australia, in FM with "
    "the squelch fully open, and the scope is paused on a strong packet transmission, whose spectrum rises well above "
    "the noise at the centre of the display. The Packet window lists twelve frames from eight stations, received over "
    "about ten minutes, each with the time, the source station, a summary and the raw frame, and its top row reports "
    "that no received audio was lost on the network. Most were relayed by the VK2AMW-3 digipeater. They include two "
    "bush fire incident objects passed on from the Internet as third-party traffic by VK2HFF-5, an object for the "
    "repeater on 146.850 MHz, the beacons of the digipeaters VK2RHR-1 and VK2RAG-1, the first with its voltage and "
    "temperature and a telemetry frame, two weather reports and a node beacon from VK2RZ, and three Mic-E reports "
    "from the handheld station VK2APL. " + tail)

# ---- Title slide and "The Main Window": the main window of 15 December 2026 at 22:15, with the VFO, BSR, MEM,
# AN, MN, DSP, CW and AUDIO buttons and the supply meters (figures/source/main-window.png: the full-screen
# screenshot below the menu bar of macOS, reduced to 1600 x 1006 pixels), which is wider than the earlier one.
MAIN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "main-window.png")
MAIN_W, MAIN_H = 1600, 1006


def swap_picture(slide, name, x, y, h, descr=None):
    """Replace the picture called name by MAIN, h inches high at (x, y), keeping its place in the z-order."""
    for sh in list(slide.shapes):
        if sh.name == name:
            el = sh._element; parent = el.getparent(); index = parent.index(el)
            rid = el.blipFill.blip.rEmbed; old_descr = el.nvPicPr.cNvPr.get("descr")
            pic = slide.shapes.add_picture(MAIN, Inches(x), Inches(y), height=Inches(h))
            pic.name = name
            if descr or old_descr:
                pic._element.nvPicPr.cNvPr.set("descr", descr or old_descr)
            parent.remove(pic._element); parent.insert(index, pic._element)
            parent.remove(el)
            if rid != pic._element.blipFill.blip.rEmbed:
                slide.part.drop_rel(rid)
            return pic


# Title slide: the Mac window (with a drawn title bar of 0.24 inch above the picture), and in front of it, at the
# right, the iPad in portrait (figures/source/ipad-window.png, 15 December 2026 at 22:40, with the wrapping layout, reduced to 992 pixels
# wide) in a drawn dark bezel.
title_slide = prs.slides[0]
W1 = 3.0; H1 = W1 * MAIN_H / MAIN_W; X1 = 5.45
TOP1 = 1.55
swap_picture(title_slide, "App screenshot", X1, TOP1 + 0.24, H1)
for sh in title_slide.shapes:
    if sh.name == "Window frame":
        sh.left = Inches(X1); sh.width = Inches(W1); sh.top = Inches(TOP1); sh.height = Inches(H1 + 0.24)
    elif sh.name.startswith("Window button "):
        k = int(sh.name.split()[-1]); sh.left = Inches(X1 + 0.12 + 0.15 * (k - 1)); sh.top = Inches(TOP1 + 0.08)
    elif sh.name == "Window title":            # centred in the part of the title bar the iPad leaves in view
        sh.width = Inches(1.0); sh.left = Inches((X1 + 0.5 + 9.75 - 2.46 - 0.18) / 2 - 0.5); sh.top = Inches(TOP1)

IPAD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ipad-window.png")
IPAD_W, IPAD_H = 992, 1511
for sh in list(title_slide.shapes):
    if sh.name in ("iPad frame", "iPad screenshot"):
        if sh.name == "iPad screenshot":
            rid = sh._element.blipFill.blip.rEmbed
        sh._element.getparent().remove(sh._element)
SH = 3.75; SW = SH * IPAD_W / IPAD_H; BEZEL = 0.09
FX = 9.75 - SW - 2 * BEZEL; FY = 0.88
frame = title_slide.shapes.add_shape(MSO_SHAPE.ROUNDED_RECTANGLE, Inches(FX), Inches(FY),
                                     Inches(SW + 2 * BEZEL), Inches(SH + 2 * BEZEL))
frame.name = "iPad frame"
frame.adjustments[0] = 0.06
frame.fill.solid(); frame.fill.fore_color.rgb = RGBColor(0x1C, 0x1C, 0x1E)
frame.line.color.rgb = RGBColor(0x8C, 0x8C, 0x8C); frame.line.width = Pt(0.75)
ipad_pic = title_slide.shapes.add_picture(IPAD, Inches(FX + BEZEL), Inches(FY + BEZEL), height=Inches(SH))
ipad_pic.name = "iPad screenshot"
ipad_pic._element.nvPicPr.cNvPr.set("descr", "WaveDeck on an iPad in portrait, tuned to 146.875 MHz with the "
                                    "waterfall paused")
tn = title_slide.notes_slide.notes_text_frame.paragraphs[0]
tn.runs[0].text = tn.text.replace("The picture shows the main window of the application on the Mac.",
                                  "The pictures show the main window of the application on the Mac and on an iPad held "
                                  "upright.")
for r in tn.runs[1:]:
    r._r.getparent().remove(r._r)
# drop images no longer referenced by the slide (a re-run adds the picture again)
used = {el.get("{http://schemas.openxmlformats.org/officeDocument/2006/relationships}embed")
        for el in title_slide._element.iter("{http://schemas.openxmlformats.org/drawingml/2006/main}blip")}
for rid_, rel in list(title_slide.part.rels.items()):
    if rel.reltype.endswith("/image") and rid_ not in used:
        title_slide.part.drop_rel(rid_)

# The Main Window: the picture fills the width of the space it had and is centred in it; markers follow it.
_, mw = find("The Main Window")
W4 = 4.82; H4 = W4 * MAIN_H / MAIN_W; X4 = 0.61; Y4 = 1.38 + (3.45 - H4) / 2
swap_picture(mw, "Main window", X4, Y4, H4)
MARKERS = {1: (296, 35), 2: (74, 82), 3: (652, 82), 4: (1297, 82), 5: (1513, 82), 6: (941, 161), 7: (61, 201),
           8: (1109, 201), 9: (739, 230), 10: (1351, 269), 11: (516, 324), 12: (1479, 324), 13: (403, 838)}
for sh in mw.shapes:
    if sh.name.startswith("Marker "):
        px, py = MARKERS[int(sh.name.split()[-1])]
        sh.left = Inches(X4 + px * W4 / MAIN_W) - sh.width // 2
        sh.top = Inches(Y4 + py * H4 / MAIN_H) - sh.height // 2
para = mw.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
old = notes[notes.index("In the example,"):]
notes = notes.replace(old, "In the example, the repeater on 146.875 MHz is selected, with a negative offset of 600 kHz "
    "set for transmission, the narrowest FM filter selected and the scope centred on the tuned frequency with a span of "
    "plus or minus 5 kHz. The display has been paused after a transmission on the repeater, which fills the waterfall "
    "around the red line. The supply voltage of 12.5 V is shown beside the transmit meters.")
set_notes(mw, notes)

# The Main Window: the buttons added in December 2026, after the screenshot was taken.
_, mw = find("The Main Window")
for sh in mw.shapes:
    new_key = {"Key 4": "VFO, repeater and DATA", "Key 6": "Bands, BSR, MEM, volume",
               "Key 8": "Filters, receiver functions, DSP", "Key 10": "Transmit, CW, AUDIO, meters"}.get(sh.name)
    if new_key: set_text(sh, new_key)
para = mw.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
ADDED = (" Region 4 holds the VFO and split button, region 6 the band stacking registers (BSR) and memories (MEM), "
         "region 8 the notch buttons AN and MN and the DSP settings, and region 10 the CW keyer and transmit audio "
         "settings, with the supply voltage and current.")
if "band stacking registers (BSR)" not in notes:
    notes += ADDED
set_body(mw, notes, ("VFO (variable frequency oscillator)", "MEM (memory channels)", "BSR (band stacking register)",
                     "DSP (digital signal processing)", "CW (continuous wave)"))

# Shapes added with python-pptx carry a theme style that adds a shadow; the template uses none.
for sl in prs.slides:
    for sp in sl.shapes._spTree.iter(P + "sp"):
        style = sp.find(P + "style")
        if style is not None:
            sp.remove(style)

prs.save(OUT)
print("saved", OUT, len(prs.slides), "slides")
