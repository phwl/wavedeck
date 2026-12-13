// Builds the IC705Scope overview deck and a figures-only deck (one figure per slide,
// rendered to PNG for doc/MANUAL.md). Both use the same figure code and theme.
//
//   npm install pptxgenjs
//   node build.js ../../IC705Scope-overview.pptx ../figures.pptx
//
// To refresh the PNGs: export figures.pptx to PDF (PowerPoint or LibreOffice), then
// one PNG per page, cropped, into doc/figures/figNN-name.png.
// Theme colours are written by an optional helper (THEME_HELPER=path/to/apply_theme.js);
// without it PowerPoint shows its stock palette until a theme is chosen.
const pptxgen = require("pptxgenjs");
let applyTheme = async () => {};
try { ({ applyTheme } = require(process.env.THEME_HELPER || (process.env.SKILL + "/scripts/apply_theme.js"))); }
catch { console.warn("Theme helper not found: theme colours left at PowerPoint defaults"); }
const { FIGURES, makeCtx } = require("./figures.js");

const THEME = {
  name: "IC705Scope",
  headFontFace: "Cambria",
  bodyFontFace: "Calibri",
  colors: {
    dk1: "1B2430", lt1: "FFFFFF", dk2: "14324A", lt2: "EEF2F5",
    accent1: "0E7C86", accent2: "D9822B", accent3: "3F7D4E", accent4: "6B4FA0",
    accent5: "C0392B", accent6: "6B7A88", hlink: "0E7C86", folHlink: "6B4FA0",
  },
};

const fig = (id) => FIGURES.find((f) => f.id === id);

async function buildDeck(out) {
  const pres = new pptxgen();
  pres.layout = "LAYOUT_16x9";
  pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
  pres.title = "IC705Scope";
  pres.author = "IC705Scope";
  const C = pres.SchemeColor;

  pres.defineSlideMaster({
    title: "Title",
    background: { color: C.text2 },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.7, y: 1.6, w: 8.6, h: 1.1, fontSize: 48, bold: true, color: C.background1, align: "left", valign: "bottom" }, text: "" } },
      { placeholder: { options: { name: "body", type: "body", x: 0.7, y: 2.8, w: 8.6, h: 1.2, fontSize: 18, color: C.background2, align: "left", valign: "top" }, text: "" } },
    ],
  });
  pres.defineSlideMaster({
    title: "Section",
    background: { color: C.text2 },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.7, y: 2.0, w: 8.6, h: 1.0, fontSize: 40, bold: true, color: C.background1, align: "left" }, text: "" } },
      { placeholder: { options: { name: "body", type: "body", x: 0.7, y: 3.0, w: 8.6, h: 0.6, fontSize: 16, color: C.background2, align: "left", valign: "top" }, text: "" } },
    ],
  });
  pres.defineSlideMaster({
    title: "Figure",
    background: { color: C.background1 },
    slideNumber: { x: 9.2, y: 5.3, w: 0.5, h: 0.25, fontSize: 10, color: C.accent6, align: "right" },
    objects: [
      { placeholder: { options: { name: "title", type: "title", x: 0.5, y: 0.22, w: 9.0, h: 0.62, fontSize: 30, bold: true, color: C.text2, align: "left", valign: "middle" }, text: "" } },
      { placeholder: { options: { name: "body", type: "body", x: 0.5, y: 0.82, w: 9.0, h: 0.36, fontSize: 14, color: C.accent6, align: "left", valign: "top" }, text: "" } },
    ],
  });

  const k = 0.93;
  const ox = 0.5 + (9 - 9 * k) / 2, oy = 1.3;
  const addFigureSlide = (section, title, sub, id) => {
    const s = pres.addSlide({ masterName: "Figure", sectionTitle: section });
    s.addText(title, { placeholder: "title" });
    s.addText(sub, { placeholder: "body" });
    fig(id).draw(makeCtx(pres, s, ox, oy, k, id));
    return s;
  };
  const addSection = (title, sub) => {
    pres.addSection({ title });
    const s = pres.addSlide({ masterName: "Section", sectionTitle: title });
    s.addText(title, { placeholder: "title" });
    s.addText(sub, { placeholder: "body" });
  };

  pres.addSection({ title: "Introduction" });
  let s = pres.addSlide({ masterName: "Title", sectionTitle: "Introduction" });
  s.addText("IC705Scope", { placeholder: "title" });
  s.addText("Wi-Fi control and waterfall for the Icom IC-705\non iPad and Mac", { placeholder: "body" });
  addFigureSlide("Introduction", "One app, three UDP streams", "Control, CI-V and audio share the radio's Wi-Fi link", "fig01-overview");

  addSection("Protocol", "How the bytes reach the radio");
  addFigureSlide("Protocol", "Protocol stack", "CI-V rides inside Icom's RS-BA1 session protocol over UDP", "fig02-stack");
  addFigureSlide("Protocol", "Connecting", "Handshake, login, then the CI-V and audio streams", "fig03-sequence");
  addFigureSlide("Protocol", "Every packet starts with 16 bytes", "Length, type, sequence and the two stream ids", "fig04-header");
  addFigureSlide("Protocol", "Keepalive and loss recovery", "UDP can drop packets; the session asks for them again", "fig05-keepalive");
  addFigureSlide("Protocol", "CI-V frames", "The radio's command language, numbers in BCD", "fig06-civ");
  addFigureSlide("Protocol", "From FFT to waterfall", "The radio computes the spectrum; the app paints it", "fig07-scope");

  addSection("Software", "How the app is organised");
  addFigureSlide("Software", "Four layers, one direction", "Protocol, commands and screen stay separate", "fig08-layers");
  addFigureSlide("Software", "Life of a command", "Tuning one step, down to the radio and back", "fig09-command");
  addFigureSlide("Software", "Audio both ways", "8 kHz PCM over the audio stream", "fig10-audio");
  addFigureSlide("Software", "Transmit safeguards", "Off by default; many ways back to receive", "fig11-transmit");

  addSection("Installation", "From GitHub to the air");
  addFigureSlide("Installation", "Install from GitHub", "github.com/phwl/icomapp", "fig12-install");
  addFigureSlide("Installation", "Radio settings", "Once, on the IC-705", "fig13-radio");

  await pres.writeFile({ fileName: out });
  await applyTheme(out, THEME);
}

// One figure per slide, no titles: rendered to PNG for the manual.
async function buildFigures(out) {
  const pres = new pptxgen();
  pres.defineLayout({ name: "FIG", width: 9.4, height: 4.45 });
  pres.layout = "FIG";
  pres.theme = { headFontFace: THEME.headFontFace, bodyFontFace: THEME.bodyFontFace };
  const C = pres.SchemeColor;
  pres.defineSlideMaster({ title: "Blank", background: { color: C.background1 }, objects: [] });
  for (const f of FIGURES) {
    const s = pres.addSlide({ masterName: "Blank" });
    f.draw(makeCtx(pres, s, 0.2, 0.25, 1, f.id));
  }
  await pres.writeFile({ fileName: out });
  await applyTheme(out, THEME);
}

(async () => {
  await buildDeck(process.argv[2]);
  await buildFigures(process.argv[3]);
})();
