// Figures for the WaveDeck deck and manual, drawn with native PowerPoint shapes so
// they stay editable. Each figure is designed on a 9" x 4" canvas and drawn at
// (ox, oy) with scale k.

const C = {
  ink: "000000", navy: "414141", white: "FFFFFF", mist: "F2F2F2",
  teal: "1A345E", amber: "E64626", green: "595959", purple: "8F9EC9",
  red: "E64626", grey: "8C8C8C",
};

function makeCtx(pres, slide, ox, oy, k, prefix, boost = 1.15) {
  let n = 0;
  const X = (x) => ox + x * k;
  const Y = (y) => oy + y * k;
  const S = (v) => v * k;
  const F = (pt) => Math.max(9, Math.round(pt * k * boost * 2) / 2);
  const name = (kind) => `${prefix}-${kind}-${++n}`;

  // Box with centred text. opts: fill, color, line, size, bold, font, align, shape, radius, transparency
  function box(x, y, w, h, text, o = {}) {
    const shape = o.round === false ? pres.shapes.RECTANGLE : pres.shapes.ROUNDED_RECTANGLE;
    const props = {
      x: X(x), y: Y(y), w: S(w), h: S(h),
      fill: { color: o.fill || C.mist, transparency: o.transparency || 0 },
      line: (o.noLine || !o.fill || o.fill === C.mist || o.fill === C.white && !o.line) && !o.keepLine
        ? { type: "none" } : { color: o.line || o.fill || C.navy, width: 0.75 },
      objectName: name("box"),
    };
    if (shape === pres.shapes.ROUNDED_RECTANGLE) props.rectRadius = o.radius ?? 0.05;
    if (text === undefined || text === null || text === "") {
      slide.addShape(shape, props);
      return;
    }
    slide.addText(text, {
      ...props, shape, isTextBox: true,
      fontSize: F(o.size || 12), bold: o.bold || false, color: o.color || C.ink,
      fontFace: o.font, align: o.align || "center", valign: o.valign || "middle",
      margin: o.margin ?? 3, paraSpaceAfter: 0,
    });
  }

  // Plain text label.
  function label(x, y, w, h, text, o = {}) {
    slide.addText(text, {
      x: X(x), y: Y(y), w: S(w), h: S(h), isTextBox: true, objectName: name("label"),
      fontSize: F(o.size || 11), bold: o.bold || false, italic: o.italic || false,
      color: o.color || C.ink, fontFace: o.font, align: o.align || "center",
      valign: o.valign || "middle", margin: 0,
    });
  }

  // Straight arrow from (x1,y1) to (x2,y2).
  function arrow(x1, y1, x2, y2, o = {}) {
    const line = { color: o.color || C.grey, width: o.width || 1.25 };
    if (!o.noHead) line.endArrowType = "triangle";
    if (o.both) line.beginArrowType = "triangle";
    if (o.dash) line.dashType = "dash";
    slide.addShape(pres.shapes.LINE, {
      x: X(Math.min(x1, x2)), y: Y(Math.min(y1, y2)),
      w: S(Math.abs(x2 - x1)), h: S(Math.abs(y2 - y1)),
      flipH: x2 < x1, flipV: y2 < y1, line, objectName: name("arrow"),
    });
  }

  return { box, label, arrow, X, Y, S, F };
}

// ---------------------------------------------------------------------------------------
// 1. System overview
function figOverview(c) {
  c.box(0, 0.75, 2.2, 1.75, "iPad / Mac\n\nWaveDeck", { fill: C.navy, color: C.white, size: 15, bold: true });
  c.box(6.8, 0.75, 2.2, 1.75, "IC-705\n\nbuilt-in RS-BA1\nserver", { fill: C.navy, color: C.white, size: 15, bold: true });
  c.label(2.3, 0.1, 4.4, 0.35, "Three UDP streams over Wi-Fi", { size: 13, bold: true, color: C.navy });
  const streams = [
    ["Control, UDP 50001", "login, token and stream set-up", C.grey],
    ["CI-V, UDP 50002", "commands, replies, scope", C.amber],
    ["Audio, UDP 50003", "received and transmitted PCM", C.teal],
  ];
  streams.forEach(([title, sub, col], i) => {
    const y = 0.95 + i * 0.55;
    c.arrow(2.3, y + 0.32, 6.7, y + 0.32, { color: col, both: true, width: 2.25 });
    c.label(2.3, y - 0.02, 4.4, 0.3, title + "    " + sub, { size: 11, color: C.ink });
  });
  c.box(0, 2.95, 4.3, 0.95, "Station mode\nThe radio joins an existing network and obtains its address by DHCP", { fill: C.mist, line: C.grey, size: 11.5 });
  c.box(4.7, 2.95, 4.3, 0.95, "Access point mode\nThe radio is the access point, fixed at 192.168.59.1", { fill: C.mist, line: C.grey, size: 11.5 });
}

// 2. Protocol stack
function figStack(c) {
  const left = 0, w = 6.6;
  c.box(left, 3.35, w, 0.55, "Wi-Fi (802.11)", { fill: C.grey, color: C.white, size: 12, bold: true, round: false });
  c.box(left, 2.75, w, 0.55, "IP", { fill: C.grey, color: C.white, size: 12, bold: true, round: false, transparency: 15 });
  c.box(left, 2.15, w, 0.55, "UDP, ports 50001, 50002 and 50003", { fill: C.navy, color: C.white, size: 12, bold: true, round: false });
  c.box(left, 1.3, w, 0.8, "RS-BA1 session layer\n16-byte header, sequence numbers, pings and retransmit requests",
        { fill: C.teal, color: C.white, size: 12, round: false });
  const top = [["Login, token,\nstream set-up", C.grey], ["CI-V frames\nFE FE … FD", C.amber], ["PCM audio\n8 kHz, 16-bit", C.teal]];
  top.forEach(([t, col], i) => {
    c.box(left + i * 2.233, 0.2, 2.133, 1.0, t, { fill: col, color: C.white, size: 12, bold: true, round: false, transparency: i === 1 ? 0 : 20 });
  });
  // Annotations on the right
  c.arrow(6.75, 0.7, 7.05, 0.7, { color: C.amber, noHead: true, width: 1.25 });
  c.label(7.1, 0.45, 1.9, 0.5, "Icom CI-V\nReference Guide", { size: 10.5, align: "left", color: C.ink });
  c.arrow(6.75, 1.7, 7.05, 1.7, { color: C.teal, noHead: true, width: 1.25 });
  c.label(7.1, 1.35, 1.9, 0.7, "Undocumented by Icom,\nreconstructed from\nkappanhang and wfview", { size: 10.5, align: "left", color: C.ink });
  c.arrow(6.75, 2.9, 7.05, 2.9, { color: C.grey, noHead: true, width: 1.25 });
  c.label(7.1, 2.65, 1.9, 0.5, "Apple Network\nframework (NWConnection)", { size: 10.5, align: "left", color: C.ink });
}

// 3. Connection sequence
function figSequence(c) {
  const a = 1.3, r = 7.7;
  c.box(a - 0.75, 0, 1.5, 0.42, "App", { fill: C.navy, color: C.white, size: 12, bold: true });
  c.box(r - 0.75, 0, 1.5, 0.42, "IC-705", { fill: C.navy, color: C.white, size: 12, bold: true });
  c.arrow(a, 0.42, a, 4.0, { noHead: true, color: C.grey, width: 1, dash: true });
  c.arrow(r, 0.42, r, 4.0, { noHead: true, color: C.grey, width: 1, dash: true });
  const msgs = [
    [1, "03  are you there?", C.grey], [-1, "04  I am here", C.grey],
    [1, "06  are you ready?", C.grey], [-1, "06  ready", C.grey],
    [1, "login 0x80  (user ID + password, encoded)", C.teal], [-1, "login reply 0x60  → token", C.teal],
    [1, "token confirm 0x40  (renewed every 60 s)", C.teal], [-1, "capabilities 0xA8, connection info 0x90", C.teal],
    [1, "stream request 0x90  (codecs, our CI-V & audio ports)", C.teal], [-1, "status 0x50  (radio's CI-V & audio ports)", C.teal],
    [0, "the same handshake on the CI-V and audio ports, then frames and audio", C.amber],
  ];
  msgs.forEach(([dir, text, col], i) => {
    const y = 0.75 + i * 0.3;
    if (dir === 1) c.arrow(a, y + 0.2, r, y + 0.2, { color: col });
    else if (dir === -1) c.arrow(r, y + 0.2, a, y + 0.2, { color: col });
    else c.arrow(a, y + 0.2, r, y + 0.2, { color: col, both: true, dash: true, width: 2 });
    c.label(a + 0.2, y - 0.07, r - a - 0.4, 0.26, text, { size: 10.5 });
  });
  c.label(0, 1.05, 0.95, 0.9, "stream\nhand-\nshake", { size: 10, color: C.grey, align: "left" });
  c.label(0, 2.25, 0.95, 0.9, "login &\nsession", { size: 10, color: C.teal, align: "left" });
}

// 4. Packet header
function figHeader(c) {
  const u = 9 / 19.5;
  const fields = [["length", 4, "0x00"], ["type", 2, "0x04"], ["seq", 2, "0x06"],
                  ["sender id", 4, "0x08"], ["receiver id", 4, "0x0C"], ["payload …", 3.5, "0x10"]];
  let x = 0;
  fields.forEach(([t, n, off], i) => {
    const w = n * u;
    const last = i === fields.length - 1;
    c.box(x, 0.45, w, 0.75, t, { fill: last ? C.mist : C.navy, color: last ? C.ink : C.white, size: 12.5, bold: !last, round: false, line: C.white, lineWidth: 1.5 });
    c.label(x, 0.08, 0.7, 0.3, off, { size: 10.5, color: C.grey, align: "left", font: "Courier New" });
    c.label(x, 1.25, w, 0.28, last ? "" : `${n} bytes`, { size: 10, color: C.grey });
    x += w;
  });
  c.label(0, 1.6, 9, 0.3, "The header is little-endian, and most packet kinds are also identified by length (ping 0x15, login 0x80).", { size: 11.5, color: C.ink });
  const types = [["00", "data / idle"], ["01", "retransmit request"], ["03", "are you there?"], ["04", "I am here"],
                 ["05", "disconnect"], ["06", "are you ready / ready"], ["07", "ping"]];
  types.forEach(([code, t], i) => {
    const col = i % 4, row = Math.floor(i / 4);
    const bx = col * 2.28, by = 2.15 + row * 0.8;
    c.box(bx, by, 0.6, 0.6, code, { fill: C.teal, color: C.white, size: 13, bold: true, font: "Courier New" });
    c.label(bx + 0.7, by, 1.5, 0.6, t, { size: 11.5, align: "left" });
  });
}

// 5. Keepalive and loss recovery
function figKeepalive(c) {
  c.label(0, 0.25, 1.4, 0.4, "From radio", { size: 11.5, bold: true, color: C.navy, align: "left" });
  c.label(0, 1.6, 1.4, 0.4, "From app", { size: 11.5, bold: true, color: C.navy, align: "left" });
  c.arrow(1.3, 1.0, 8.9, 1.0, { color: C.grey, width: 1 });
  c.label(8.2, 1.02, 0.8, 0.25, "time", { size: 10, color: C.grey });
  const seq = [["41", 1.5], ["42", 2.4], ["43", 3.3, true], ["44", 4.2], ["45", 5.1], ["43", 7.2, false, true]];
  seq.forEach(([t, x, lost, resent]) => {
    c.box(x, 0.25, 0.7, 0.5, t, { fill: lost ? C.white : resent ? C.amber : C.teal, color: lost ? C.red : C.white,
                                   line: lost ? C.red : undefined, size: 13, bold: true, font: "Courier New" });
    if (lost) c.label(x - 0.1, 0.72, 0.9, 0.25, "lost", { size: 10, color: C.red });
  });
  c.box(4.9, 1.45, 1.7, 0.65, "retransmit\nrequest 43", { fill: C.navy, color: C.white, size: 11 });
  c.arrow(5.75, 1.45, 7.4, 0.8, { color: C.navy });
  c.label(6.65, 1.25, 1.6, 0.3, "type 01", { size: 10, color: C.grey });
  const rules = [
    ["ping", "every 0.5 s in each direction"], ["idle", "after 0.1 s without other traffic"],
    ["re-request", "every 0.1 s, at most 4 times"], ["lost", "after 10 s of silence"],
  ];
  rules.forEach(([t, s], i) => {
    const bx = (i % 2) * 4.55, by = 2.45 + Math.floor(i / 2) * 0.75;
    c.box(bx, by, 1.3, 0.55, t, { fill: C.teal, color: C.white, size: 12, bold: true });
    c.label(bx + 1.45, by, 3.0, 0.55, s, { size: 12, align: "left" });
  });
}

// 6. CI-V frame
function figCIV(c) {
  const parts = [["FE", "preamble"], ["FE", ""], ["A4", "to\n(radio)"], ["E0", "from\n(app)"],
                 ["Cn", "command"], ["Sc", "sub-\ncommand"], ["data…", "BCD"], ["FD", "end"]];
  const w = [0.8, 0.8, 0.8, 0.8, 0.8, 0.8, 1.9, 0.8];
  let x = 0.35;
  parts.forEach(([t, l], i) => {
    const fill = i < 2 || i === 7 ? C.grey : i < 4 ? C.navy : i < 6 ? C.amber : C.mist;
    c.box(x, 0.2, w[i], 0.65, t, { fill, color: i === 6 ? C.ink : C.white, size: 15, bold: true, font: "Courier New", round: false, line: C.white, lineWidth: 1.5 });
    c.label(x, 0.9, w[i], 0.5, l, { size: 10.5, color: C.grey });
    x += w[i];
  });
  c.label(0, 1.55, 9, 0.35, "Example: setting 14.074 000 MHz with command 05 (five BCD bytes, least significant first)", { size: 12, bold: true, color: C.navy });
  const ex = ["FE", "FE", "A4", "E0", "05", "00", "40", "07", "14", "00", "FD"];
  ex.forEach((t, i) => {
    const fill = i >= 5 && i <= 9 ? C.amber : C.navy;
    c.box(0.35 + i * 0.75, 2.0, 0.7, 0.55, t, { fill, color: C.white, size: 14, bold: true, font: "Courier New", round: false });
  });
  const digits = [["00", "×1 Hz"], ["40", "×100 Hz"], ["07", "×10 kHz"], ["14", "×1 MHz"], ["00", "×100 MHz"]];
  digits.forEach(([d, l], i) => c.label(0.35 + (5 + i) * 0.75, 2.6, 0.7, 0.3, l, { size: 9.5, color: C.grey }));
  c.label(0.35, 3.05, 8.3, 0.35, "Reply  FE FE E0 A4 FB FD = accepted,   FA = refused", { size: 12, font: "Courier New", align: "left" });
  c.label(0.35, 3.45, 8.3, 0.35, "Changes made on the radio are reported unprompted to address 00 (broadcast).", { size: 11.5, align: "left", color: C.grey });
}

// 7. Scope data to waterfall
function figScope(c) {
  const steps = [["IC-705 DSP", "FFT of the band"], ["CI-V 27 00", "475 points"],
                 ["ScopeAssembler", "parts into sweeps"], ["WaterfallRenderer", "floor, contrast, palette"],
                 ["Screen", "spectrum + waterfall"]];
  steps.forEach(([t, s], i) => {
    const x = i * 1.85;
    c.box(x, 0, 1.6, 0.9, t + "\n" + s, { fill: i === 1 ? C.amber : i === 4 ? C.navy : C.teal, color: C.white, size: 11, bold: false });
    if (i < steps.length - 1) c.arrow(x + 1.62, 0.45, x + 1.83, 0.45, { color: C.navy });
  });
  // Mini waterfall: noise, a carrier and an SSB signal.
  const pal = ["0B1E3B", "123E6B", "1A6E8E", "2FA38C", "9AC74B", "F2C94C", "F2994A", "EB5757"];
  const cols = 30, rows = 8, cw = 4.6 / cols, ch = 2.3 / rows, x0 = 0, y0 = 1.3;
  let seed = 7;
  const rnd = () => ((seed = (seed * 9301 + 49297) % 233280) / 233280);
  for (let r = 0; r < rows; r++) {
    for (let q = 0; q < cols; q++) {
      let v = Math.floor(rnd() * 2);
      if (q === 8) v = 7;
      if (q >= 18 && q <= 22 && (r % 3 !== 2)) v = 3 + Math.floor(rnd() * 3);
      c.box(x0 + q * cw, y0 + r * ch, cw, ch, "", { fill: pal[v], round: false, noLine: true });
    }
  }
  c.label(x0, y0 + 2.35, 4.6, 0.3, "A carrier appears as a line, SSB as a ragged band.", { size: 10.5, color: C.grey });
  // Colour mapping bar
  pal.forEach((p, i) => c.box(5.65 + i * 0.4, 1.75, 0.4, 0.45, "", { fill: p, round: false, noLine: true }));
  c.box(4.95, 1.75, 0.7, 0.45, "", { fill: "000000", round: false, noLine: true });
  c.label(4.95, 1.35, 0.7, 0.35, "floor", { size: 10.5, color: C.grey });
  c.label(5.65, 1.35, 3.2, 0.35, "range (contrast)", { size: 10.5, color: C.grey });
  c.label(4.9, 2.3, 4.1, 0.6, "amplitude → colour index\n(a − floor·A)·(N−1) / (range·A)", { size: 11, color: C.ink });
  c.label(4.9, 3.0, 4.1, 0.55, "Pause freezes the display while the radio continues.", { size: 11, color: C.navy, bold: true });
}

// 8. Software layers
function figLayers(c) {
  const layers = [
    ["GUI", C.purple, "ContentView, panels, KeyMap, AudioPlayer, MicrophoneCapture, RadioStore", "actions ↓   RigState ↑"],
    ["Radio control", C.green, "RadioController, CommandQueue, RigState, RigProfile, ScopeAssembler", "commands ↓   messages ↑"],
    ["CI-V codec", C.amber, "CIVCodec, RadioCommand, RadioMessage, CIVFrame, BCD", "bytes ↓↑   (RadioLink)"],
    ["Transport", C.teal, "IcomNetworkLink, IcomUDPStream, packet builder and parser, passcode", "UDP ↓↑   Wi-Fi"],
  ];
  layers.forEach(([n, col, mods, iface], i) => {
    const y = i * 0.95;
    c.box(0, y, 1.75, 0.8, n, { fill: col, color: C.white, size: 13, bold: true });
    c.box(1.85, y, 4.85, 0.8, mods, { fill: C.mist, line: col, size: 11, lineWidth: 1.5 });
    c.label(6.85, y, 2.15, 0.8, iface, { size: 11, color: C.navy, align: "left" });
  });
  c.label(0, 3.8, 9, 0.25, "Each layer depends only on the layer below it, as checked by scripts/check-layers.sh.", { size: 10.5, color: C.grey });
}

// 9. Life of a command
function figCommand(c) {
  const row1 = [["Key press or tap", "GUI event"], ["RadioStore", "next run-loop turn"],
                ["RadioController", "display updated at once"], ["CommandQueue", "one in flight, 0.5 s limit"]];
  row1.forEach(([t, s], i) => {
    const x = i * 2.3;
    c.box(x, 0, 2.0, 0.8, t + "\n" + s, { fill: i < 2 ? C.purple : C.green, color: C.white, size: 11 });
    if (i < 3) c.arrow(x + 2.02, 0.4, x + 2.28, 0.4);
  });
  c.arrow(7.9, 0.82, 7.9, 1.18);
  const row2 = [["IC-705", "via Wi-Fi"], ["IcomNetworkLink", "CI-V stream, sequence numbers"], ["CIVCodec.encode", "FE FE A4 E0 05 … FD"]];
  row2.forEach(([t, s], i) => {
    const x = 2.3 + i * 2.3;
    c.box(x, 1.2, 2.0, 0.8, t + "\n" + s, { fill: i === 0 ? C.navy : i === 1 ? C.teal : C.amber, color: C.white, size: 11 });
    if (i > 0) c.arrow(x - 0.02, 1.6, x - 0.28, 1.6);
  });
  c.label(0, 2.25, 9, 0.3, "replies and reports return upward", { size: 11, italic: true, color: C.grey });
  const row3 = [["reply", "FB / data"], ["CIVFrameParser", ""], ["CIVCodec.decode", "RadioMessage"],
                ["queue + RigState", "next command"], ["SwiftUI", "redraw"]];
  row3.forEach(([t, s], i) => {
    const x = i * 1.84;
    c.box(x, 2.65, 1.6, 0.75, s ? t + "\n" + s : t, { fill: C.mist, line: C.teal, size: 10.5, lineWidth: 1.5 });
    if (i < row3.length - 1) c.arrow(x + 1.62, 3.02, x + 1.82, 3.02, { color: C.teal, dash: true });
  });
  c.arrow(2.6, 2.02, 0.8, 2.63, { color: C.teal, dash: true });
  c.label(0, 3.55, 9, 0.4, "Frequency reports are ignored for 0.8 s after a change by the app, so a held key steps evenly.", { size: 10.5, color: C.navy });
}

// 10. Audio paths
function figAudio(c) {
  const rx = [["IC-705", "AF out"], ["UDP audio", "8 kHz, 16-bit"], ["Jitter buffer", "0.15 to 0.5 s"],
              ["AVAudioEngine", "volume, mute"], ["Speaker", ""]];
  const tx = [["Microphone", "44.1 or 48 kHz"], ["Converter", "8 kHz mono, limiter"], ["Paced packets", "every 20 ms"],
              ["UDP audio", "50 packets/s"], ["IC-705", "MOD input WLAN"]];
  c.label(0, 0.05, 1.0, 0.8, "Receive", { size: 13, bold: true, color: C.teal, align: "left" });
  c.label(0, 2.05, 1.0, 0.8, "Transmit", { size: 13, bold: true, color: C.red, align: "left" });
  [[rx, 0, C.teal], [tx, 2.0, C.red]].forEach(([lane, y, col]) => {
    lane.forEach(([t, s], i) => {
      const x = 1.1 + i * 1.6;
      const end = (lane === rx && i === 0) || (lane === tx && i === 4);
      c.box(x, y, 1.4, 0.85, s ? t + "\n" + s : t, { fill: end ? C.navy : C.mist, color: end ? C.white : C.ink, line: col, size: 10.5, lineWidth: 1.5 });
      if (i < lane.length - 1) c.arrow(x + 1.42, y + 0.42, x + 1.58, y + 0.42, { color: col });
    });
  });
  c.label(1.1, 1.0, 7.9, 0.5, "A short reserve absorbs Wi-Fi jitter, and any late backlog is dropped.", { size: 11, color: C.ink });
  c.label(1.1, 3.0, 7.9, 0.6, "The radio uses this audio only when DATA OFF MOD and DATA MOD are set to WLAN.", { size: 11, color: C.ink });
}

// 11. Transmit safeguards
function figTransmit(c) {
  c.box(0.3, 1.1, 1.6, 1.2, "RX", { fill: C.teal, color: C.white, size: 22, bold: true, radius: 0.5 });
  c.box(4.3, 1.1, 1.6, 1.2, "TX", { fill: C.red, color: C.white, size: 22, bold: true, radius: 0.5 });
  c.arrow(1.95, 1.4, 4.25, 1.4, { color: C.red, width: 2 });
  c.label(1.95, 0.75, 2.3, 0.6, "PTT, 1C 00 01\n(TX enabled, microphone permitted)", { size: 10.5 });
  c.arrow(4.25, 2.0, 1.95, 2.0, { color: C.teal, width: 2 });
  c.label(1.95, 2.05, 2.3, 0.6, "1C 00 00, sent twice", { size: 10.5 });
  const triggers = ["PTT released", "180 s limit", "App not active", "Connection lost", "Radio refuses or reports RX"];
  c.label(6.4, 0, 2.6, 0.35, "Conditions that release TX", { size: 11.5, bold: true, color: C.navy, align: "left" });
  triggers.forEach((t, i) => c.box(6.4, 0.4 + i * 0.6, 2.6, 0.48, t, { fill: C.mist, line: C.red, size: 11, lineWidth: 1.25 }));
  c.box(0.3, 3.15, 5.6, 0.6, "On air, the frame, frequency and TX badge turn red.", { fill: C.red, color: C.white, size: 12, bold: true, transparency: 10 });
}

// 12. Install from GitHub
function figInstall(c) {
  const steps = [
    ["1  Source", "github.com/\nphwl/wavedeck,\nZIP or git clone"],
    ["2  Project", "app/WaveDeck.\nxcodeproj in\nXcode 16 or later"],
    ["3  Signing", "development team\nchosen for signing\n(free Apple ID)"],
    ["4  Build", "iPadOS 17 or\nmacOS 14,\ntests with ⌘U"],
    ["5  Connection", "address, user ID\nand password,\nLocal Network on"],
  ];
  steps.forEach(([t, s], i) => {
    const x = i * 1.84;
    c.box(x, 0, 1.6, 0.55, t, { fill: C.navy, color: C.white, size: 12, bold: true });
    c.box(x, 0.6, 1.6, 1.35, s, { fill: C.mist, line: C.navy, size: 10.5 });
    if (i < steps.length - 1) c.arrow(x + 1.62, 0.27, x + 1.82, 0.27);
  });
  c.box(0, 2.35, 9, 0.75, "Swift Playgrounds alternative: a new App project containing the Swift files from App, Transport,\nCIV, Radio and GUI, with the Local Network and Microphone capabilities added.",
        { fill: C.mist, line: C.grey, size: 11, align: "left", margin: 8 });
  c.label(0, 3.3, 9, 0.4, "The radio serves one client at a time, so wfview and RS-BA1 must be closed first.", { size: 11, color: C.navy, bold: true });
}

// 13. Radio settings
function figRadio(c) {
  const cards = [
    ["SET ▸ WLAN Set ▸ Remote Settings", "Network Control ON, User1 ID and password\nports 50001, 50002, 50003\nInternet Access Line FTTH (default)", C.teal],
    ["SET ▸ Connectors ▸ MOD Input", "DATA OFF MOD set to WLAN\nDATA MOD set to WLAN\n(also settable from the app)", C.red],
    ["SET ▸ Connectors ▸ CI-V", "CI-V address A4 (default)\nCI-V Transceive ON\n(immediate dial updates)", C.amber],
    ["WLAN Set ▸ Connection Type", "Station mode, DHCP address\nAccess point mode, 192.168.59.1\n(device on 192.168.59.x)", C.navy],
  ];
  cards.forEach(([t, s, col], i) => {
    const x = (i % 2) * 4.6, y = Math.floor(i / 2) * 1.75;
    c.box(x, y, 4.4, 0.5, t, { fill: col, color: C.white, size: 12, bold: true });
    c.box(x, y + 0.52, 4.4, 1.05, s, { fill: C.mist, line: col, size: 11.5, lineWidth: 1.5 });
  });
  c.label(0, 3.6, 9, 0.35, "Network settings take effect after a restart. Router settings, 20 MHz width and channel 1, 6 or 11.", { size: 11, color: C.grey });
}

const FIGURES = [
  { id: "fig01-overview", draw: figOverview },
  { id: "fig02-stack", draw: figStack },
  { id: "fig03-sequence", draw: figSequence },
  { id: "fig04-header", draw: figHeader },
  { id: "fig05-keepalive", draw: figKeepalive },
  { id: "fig06-civ", draw: figCIV },
  { id: "fig07-scope", draw: figScope },
  { id: "fig08-layers", draw: figLayers },
  { id: "fig09-command", draw: figCommand },
  { id: "fig10-audio", draw: figAudio },
  { id: "fig11-transmit", draw: figTransmit },
  { id: "fig12-install", draw: figInstall },
  { id: "fig13-radio", draw: figRadio },
];

module.exports = { FIGURES, makeCtx, C };
