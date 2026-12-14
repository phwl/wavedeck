// One figure per slide, placed where it will sit on the template's content slides.
// The same file (doc/figures/figures.pptx) is exported to PDF and cropped to give the PNGs in the manual.
//   node build_tpl_figs.js figures.pptx
const pptxgen = require("pptxgenjs");
const { FIGURES, makeCtx } = require("./figures_tpl.js");
(async () => {
  const pres = new pptxgen();
  pres.layout = "LAYOUT_16x9";
  const k = 0.775, ox = (10 - 9 * k) / 2, oy = 1.32;
  for (const f of FIGURES) {
    const s = pres.addSlide();
    f.draw(makeCtx(pres, s, ox, oy, k, f.id));
  }
  await pres.writeFile({ fileName: process.argv[2] });
})();
