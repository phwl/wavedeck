"""APRS decoder slides, applied to the deck that compose_tpl.py produces.

    python3 aprs_slides.py WaveDeck-overview.pptx WaveDeck-overview.pptx

Updates the notes of "APRS Decoder" (the duplicate rule), removes "APRS Decoder Evaluation" and
"APRS Beacon on the Air",
rebuilds "APRS Decoder Benchmark" with the results of 15 December 2026 for Tracks 1 to 4
(aprs-tests/README.md), lists aprs-tests on "Repository Organisation", and updates the sizes on
"Implementation in Swift" for the repair of frames. Running it again gives the same deck.
"""
import copy, re, sys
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
    "FIR": "finite impulse response", "FM": "frequency modulation", "HDLC": "High-Level Data Link Control",
    "LSB": "least significant bit", "NRZI": "non-return-to-zero inverted", "PCM": "pulse code modulation",
    "PID": "protocol identifier", "PLL": "phase-locked loop", "SSID": "secondary station identifier",
    "TNC": "terminal node controller", "UI": "unnumbered information",
}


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

# ---- Implementation in Swift: sizes after repair was added (packet layer 769 lines of code; 82 tests)
_, im = find("Implementation in Swift")
for sh in im.shapes:
    if sh.name == "Stat 1 value": set_text(sh, "7,300")
    if sh.name == "Stat 3 value": set_text(sh, "82")
    if sh.name == "Code per layer":
        old = sh.chart.plots[0]
        labels = [str(c) for c in old.categories]
        vals = list(old.series[0].values); vals[labels.index("Packet (TNC)")] = 769
        cd = CategoryChartData(); cd.categories = labels
        cd.add_series(old.series[0].name, vals); sh.chart.replace_data(cd)
para = im.notes_slide.notes_text_frame.paragraphs[0]
notes = para.text
for a, b in (("about 9,350 lines", "about 9,500 lines"), ("about 7,200 are code", "about 7,300 are code"),
             ("Eighty unit tests", "Eighty-two unit tests")):
    notes = notes.replace(a, b)
set_notes(im, notes)
for sh in repo.shapes:
    if sh.name == "Folder group 2 text":
        for p_ in sh.text_frame.paragraphs:
            for r in p_.runs:
                r.text = r.text.replace("80 unit tests", "82 unit tests")

# Shapes added with python-pptx carry a theme style that adds a shadow; the template uses none.
for sl in prs.slides:
    for sp in sl.shapes._spTree.iter(P + "sp"):
        style = sp.find(P + "style")
        if style is not None:
            sp.remove(style)

prs.save(OUT)
print("saved", OUT, len(prs.slides), "slides")
