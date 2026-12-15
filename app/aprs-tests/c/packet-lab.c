// packet-lab: packet-bench (a C copy of WaveDeck's packet receiver) with the experiments of the
// APRS tests. With no option it decodes exactly as the app does (and as packet-bench does).
//
// 1. Repair (-r). When the frame between two flags fails its CRC, and the frame followed a preamble
//    (three flags within 120 bits), the least reliable tone decisions are flipped, in order of
//    the summed |mark - g*space| margins, until the CRC passes, every address is a valid call
//    sign and the frame is UI with no layer 3 (03 F0; -u drops that last check). A flipped tone
//    changes two adjacent bits after NRZI. The app uses up to 2 flips in 78 tries (-r 2 78, the
//    default here); -r 0 0 turns repair off. Optionally single bits (-s, as Dire Wolf's -F 1
//    does) and clock slips (-l: delete or repeat one tone) are tried as well.
// 2. Slicer failures (-a). When a slicer fails on a frame that another slicer decodes, the
//    decoded copy is re-encoded and compared with what the failing slicer heard: the number of
//    bit errors, whether the length differs (a clock slip), and how the wrong bits ranked by margin.
// 3. Missed frames (-T truth.txt). The truth is a list of frames, "time_s hexbytes" per line
//    (scripts/dw2truth.py makes it from Dire Wolf's atest -h). Every slicer's tone stream is kept;
//    each truth frame that no slicer decoded is aligned with each stream near it (edit distance,
//    free start and end) and the best slicer's substitutions and insertions/deletions are listed.
//    Also listed: truth frames decoded but not reported (duplicate rule), and reported frames
//    that are not in the truth, with any copy of the same bytes within 3 s.
// 4. Bit-clock variants (all off by default, as in the app):
//     -I       place each tone change between samples by interpolating the zero crossing
//     -H h     hysteresis: an edge moves the clock only once |mark - g*space| passes h
//     -D b     glitch rejection: an edge moves the clock only if the new state lasts b bits
//     -L kl ks with -M m: gain kl while locked and ks while searching; m = 1: locked after a
//              preamble; m = 2: locked when 13 of the last 16 edges fell within 0.2 bit of the
//              expected instant (a data carrier detect from the edge timing)
// 5. Duplicate rule (-W f): a frame equal to one reported within f times its own duration is
//    dropped. The app uses f = 0.5 (the default here); -W 0 restores the former rule, 2 s.
//
//   packet-lab file.wav [options]
//     -r F T  repair with up to F tone flips (0..3) among the 12 least reliable, at most T tries
//             (default 2 78, as the app; 0 0 = no repair)   -u  repaired frames need not be UI
//     -s      also single-bit flips        -l K   also slips at the K least reliable tones
//     -a      slicer-failure analysis      -T f   missed-frame analysis against truth file f
//     -v      list frames: time, path, slicer gain, R if repaired, addresses and info
//     -g gains (dB, comma separated), -p both|raw|bp, -k bit-clock gain, -w window ms, -d decay s
//
// Build: cc -O2 -o packet-lab packet-lab.c -lm
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <stdint.h>

#define MAXS 16
#define MAXBITS (400 * 8 + 8)

typedef struct { double step, phase; double *I, *Q; int n, idx; double sI, sQ; } Corr;
static void corr_init(Corr *c, double hz, double fs, int win) {
    c->step = 2 * M_PI * hz / fs; c->phase = 0; c->n = win; c->idx = 0; c->sI = c->sQ = 0;
    c->I = calloc(win, sizeof(double)); c->Q = calloc(win, sizeof(double));
}
static float corr_proc(Corr *c, float x) {
    double i = (double)x * cos(c->phase), q = (double)x * sin(c->phase);
    c->phase += c->step; if (c->phase > 2 * M_PI) c->phase -= 2 * M_PI;
    c->sI += i - c->I[c->idx]; c->sQ += q - c->Q[c->idx];
    c->I[c->idx] = i; c->Q[c->idx] = q; c->idx = (c->idx + 1) % c->n;
    return (float)sqrt(c->sI * c->sI + c->sQ * c->sQ);
}

typedef struct { float *taps, *hist; int n, idx; } FIR;
static double sinc(double x) { return x == 0 ? 1 : sin(M_PI * x) / (M_PI * x); }
static void fir_init(FIR *f, double fs) {
    int n = ((int)lround(fs * 0.008)) | 1; double mid = (n - 1) / 2.0;
    f->n = n; f->idx = 0; f->taps = calloc(n, sizeof(float)); f->hist = calloc(n, sizeof(float));
    for (int i = 0; i < n; i++) {
        double k = i - mid;
        double ideal = 2 * 2500 / fs * sinc(2 * 2500 * k / fs) - 2 * 900 / fs * sinc(2 * 900 * k / fs);
        double w = 0.54 - 0.46 * cos(2 * M_PI * i / (n - 1));
        f->taps[i] = (float)(ideal * w);
    }
}
static float fir_proc(FIR *f, float x) {
    f->hist[f->idx] = x; float s = 0; int j = f->idx;
    for (int t = 0; t < f->n; t++) { s += f->taps[t] * f->hist[j]; j = j == 0 ? f->n - 1 : j - 1; }
    f->idx = (f->idx + 1) % f->n; return s;
}

typedef struct { int ones, inFrame, nbits, flag; long bitno, flags[8]; int nflags; uint8_t bits[MAXBITS]; } HDLC;
static uint16_t fcs(const uint8_t *b, int n) {
    uint16_t crc = 0xFFFF;
    for (int i = 0; i < n; i++) { crc ^= b[i]; for (int k = 0; k < 8; k++) crc = (crc & 1) ? (crc >> 1) ^ 0x8408 : crc >> 1; }
    return ~crc;
}
static void h_append(HDLC *h, int bit) {
    if (!h->inFrame) return;
    h->bits[h->nbits++] = bit;
    if (h->nbits > 400 * 8) { h->inFrame = 0; h->nbits = 0; }
}
// returns frame length (body, without FCS) into out, or 0
static int h_finish(HDLC *h, uint8_t *out) {
    if (!h->inFrame || h->nbits < 7) return 0;
    int n = h->nbits - 7;
    if (n % 8 || n / 8 < 18) return 0;
    int nb = n / 8; memset(out, 0, nb);
    for (int i = 0; i < n; i++) if (h->bits[i]) out[i / 8] |= 1 << (i % 8);
    uint16_t rx = out[nb - 2] | out[nb - 1] << 8;
    return fcs(out, nb - 2) == rx ? nb - 2 : 0;
}
static int h_proc(HDLC *h, int bit, uint8_t *out) {
    h->bitno++; h->flag = 0;
    if (bit) {
        if (++h->ones >= 7) { h->inFrame = 0; h->nbits = 0; return 0; }
        h_append(h, 1); return 0;
    }
    int ones = h->ones; h->ones = 0;
    if (ones == 6) { h->flag = 1; int r = h_finish(h, out); h->inFrame = 1; h->nbits = 0; return r; }
    if (ones == 5) return 0;
    h_append(h, 0); return 0;
}

#define MAXRAW 4000
typedef struct { float gain; double step, phase; int level, lastTone; HDLC h;
                 uint8_t tone[MAXRAW]; float margin[MAXRAW]; int nraw, prevTone, overflow, preamble; void *seg;
                 float vprev; double zage; int cstate, pend; long pendN; uint32_t ghist, ehist; } Slicer;

// ---- Repair: flip the least reliable tone decisions until the CRC passes --------------------
// ---- Clock variants (all off = WaveDeck as it is) --------------------------------------------
// -I       interpolate the zero crossing between samples
// -H h     hysteresis on the edges that drive the clock (|v| must pass h)
// -D b     an edge moves the clock only if the new state lasts b bits (glitch rejection)
// -L kl ks locked/searching gains; -M m: 1 = locked while after a preamble, 2 = locked by edge timing (DCD)
static int C_INTERP = 0, C_LOCK = 0; static double C_HYST = 0, C_DEB = 0, C_KL = 0.3, C_KS = 0.3;
static long C_edges = 0; static double DUP_FRAC = 0.5; // -W f: duplicates only within f x the frame's duration (0 = 2 s)
static int R_K = 12, R_MAXF = 2, R_TRIES = 78, R_ON = 1, R_SINGLE = 0, R_SLIP = 0, R_UI = 1; static long slipRepaired = 0;   // repair as the app
static long repairAttempts = 0, repaired = 0;
// raw (stuffed, NRZI-decoded) bits from tones; returns body length or 0
static int frame_from_raw(const uint8_t *R, int n, uint8_t *out) {
    static uint8_t bits[MAXRAW]; int nb = 0, ones = 0;
    for (int i = 0; i < n; i++) {
        int b = R[i];
        if (b) { if (++ones > 5) return 0; bits[nb++] = 1; }
        else { if (ones == 5) { ones = 0; continue; } ones = 0; bits[nb++] = 0; }
    }
    if (nb % 8 || nb / 8 < 18 || nb / 8 > 400) return 0;
    int len = nb / 8; memset(out, 0, len);
    for (int i = 0; i < nb; i++) if (bits[i]) out[i / 8] |= 1 << (i % 8);
    return fcs(out, len - 2) == (out[len - 2] | out[len - 1] << 8) ? len - 2 : 0;
}
static int addr_strict(const uint8_t *b, int n) {     // every address is letters, digits, spaces
    int i = 0;
    for (int a = 0; a < 10; a++) {
        if (i + 7 > n) return 0;
        for (int k = 0; k < 6; k++) { int c = b[i + k] >> 1, lo = b[i + k] & 1;
            if (lo || !((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == ' ')) return 0; }
        int last = b[i + 6] & 1; i += 7; if (last) return a >= 1;
    }
    return 0;
}
static int aprs_ui(const uint8_t *b, int n) {     // a repaired frame must be UI with no layer 3 (03 F0)
    if (!R_UI) return 1;                          // and hold only APRS characters (Dire Wolf's test); -u: off
    int i = 0; while (i + 7 <= n && !(b[i + 6] & 1)) i += 7;
    i += 7; if (!(i + 1 < n && b[i] == 0x03 && b[i + 1] == 0xF0)) return 0;
    for (int j = i + 2; j < n; j++) {
        int c = b[j];
        if (!((c >= 0x1c && c <= 0x7f) || c == 0x0a || c == 0x0d || c == 0x80 || c == 0x9f
              || c == 0xc2 || c == 0xb0 || c == 0xf8)) return 0;
    }
    return 1;
}
typedef struct { double cost; int idx[4]; int n; } Combo;
// ---- Analysis: errors of failed segments against a frame decoded by another slicer ----------
static int A_ON = 0; static long A_len_mismatch = 0, A_hist[12], A_rank[6][5], A_n = 0;   // ranks: <=3, <=6, <=12, <=24, >24
typedef struct { uint8_t tone[MAXRAW]; float margin[MAXRAW]; int n, prev; long t; int pending; } Seg;
typedef struct { uint8_t b[420]; int n; long t; } Truth;
static Truth truths[16]; static int ntruth = 0;
static int stuffed_raw(const uint8_t *body, int n, uint8_t *R) {   // body + FCS, bit-stuffed, LSB first
    uint8_t buf[420]; memcpy(buf, body, n); uint16_t c = fcs(body, n); buf[n] = c & 0xFF; buf[n + 1] = c >> 8;
    int nb = 0, ones = 0;
    for (int i = 0; i < n + 2; i++) for (int k = 0; k < 8; k++) {
        int b = (buf[i] >> k) & 1; R[nb++] = b;
        if (b) { if (++ones == 5) { R[nb++] = 0; ones = 0; } } else ones = 0;
    }
    return nb;
}
static void analyse(Seg *g, const Truth *tr) {
    static uint8_t T[MAXRAW], R[MAXRAW]; int n = g->n, last = g->prev;
    for (int i = 0; i < n; i++) { R[i] = g->tone[i] == last; last = g->tone[i]; }
    int nt = stuffed_raw(tr->b, tr->n, T);
    A_n++;
    if (nt != n) { A_len_mismatch++; return; }
    int ne = 0, err[MAXRAW];
    for (int i = 0; i < n; i++) if (R[i] != T[i]) err[ne++] = i;
    A_hist[ne < 11 ? ne : 11]++;
    if (ne == 0 || ne > 6) return;
    // reliability of raw bit i: the weaker of the two tone decisions that form it
    static float rel[MAXRAW];
    for (int i = 0; i < n; i++) rel[i] = i ? fminf(g->margin[i], g->margin[i - 1]) : g->margin[0];
    int worst = 0;
    for (int e = 0; e < ne; e++) { int r = 0; for (int i = 0; i < n; i++) if (rel[i] < rel[err[e]]) r++; if (r > worst) worst = r; }
    int b = worst < 3 ? 0 : worst < 6 ? 1 : worst < 12 ? 2 : worst < 24 ? 3 : 4;
    A_rank[ne - 1][b]++;
}
static int cmpc(const void *a, const void *b) { double d = ((Combo *)a)->cost - ((Combo *)b)->cost; return d < 0 ? -1 : d > 0; }
static int repair(Slicer *sl, uint8_t *out) {
    int n = sl->nraw - 8;                               // without the closing flag
    if (n < 18 * 8 || n > 330 * 8) return 0;
    repairAttempts++;
    int K = R_K, pos[32];                               // K least reliable, not the last tone
    int used[MAXRAW] = {0};
    for (int k = 0; k < K; k++) {
        int best = -1;
        for (int i = 0; i < n - 1; i++) if (!used[i] && (best < 0 || sl->margin[i] < sl->margin[best])) best = i;
        pos[k] = best; used[best] = 1;
    }
    int U = R_SINGLE ? 2 * K : K; double cost[64];
    for (int u = 0; u < U; u++) cost[u] = sl->margin[pos[u % K]];
    static Combo C[50000]; int nc = 0;
    for (int a = 0; a < U; a++) {
        C[nc++] = (Combo){cost[a], {a}, 1};
        if (R_MAXF < 2) continue;
        for (int b = a + 1; b < U; b++) {
            if (b % K == a % K) continue;
            C[nc++] = (Combo){cost[a] + cost[b], {a, b}, 2};
            if (R_MAXF < 3) continue;
            for (int c = b + 1; c < U; c++) {
                if (c % K == a % K || c % K == b % K) continue;
                C[nc++] = (Combo){cost[a] + cost[b] + cost[c], {a, b, c}, 3};
            }
        }
    }
    qsort(C, nc, sizeof *C, cmpc);
    static uint8_t R[MAXRAW]; int last = sl->prevTone;
    for (int i = 0; i < n; i++) { R[i] = sl->tone[i] == last; last = sl->tone[i]; }
    for (int t = 0; t < nc && t < R_TRIES; t++) {
        for (int k = 0; k < C[t].n; k++) { int u = C[t].idx[k], i = pos[u % K]; R[i] ^= 1; if (u < K) R[i + 1] ^= 1; }
        int len = frame_from_raw(R, n, out);
        for (int k = 0; k < C[t].n; k++) { int u = C[t].idx[k], i = pos[u % K]; R[i] ^= 1; if (u < K) R[i + 1] ^= 1; }
        if (len && addr_strict(out, len) && aprs_ui(out, len)) { repaired++; return len; }
    }
    if (!R_SLIP) return 0;
    // clock slips: delete or duplicate one of the least reliable tone decisions
    int K2 = R_SLIP, p2[64]; int used2[MAXRAW] = {0};
    for (int k = 0; k < K2; k++) {
        int best = -1;
        for (int i = 1; i < n - 1; i++) if (!used2[i] && (best < 0 || sl->margin[i] < sl->margin[best])) best = i;
        p2[k] = best; used2[best] = 1;
    }
    static uint8_t T2[MAXRAW + 1], R2[MAXRAW + 1];
    for (int k = 0; k < K2; k++) for (int ins = 0; ins < 2; ins++) {
        int m = 0, i0 = p2[k];
        for (int i = 0; i < n; i++) { if (i == i0) { if (ins) T2[m++] = sl->tone[i]; else continue; } T2[m++] = sl->tone[i]; }
        int lastT = sl->prevTone; for (int i = 0; i < m; i++) { R2[i] = T2[i] == lastT; lastT = T2[i]; }
        int len = frame_from_raw(R2, m, out);
        if (len && addr_strict(out, len) && aprs_ui(out, len)) { repaired++; slipRepaired++; return len; }
    }
    return 0;
}

typedef struct { int filtered; FIR fir; Corr m, s; float mp, sp, att, dec; Slicer sl[MAXS]; int ns; } Path;

static int ax25_ok(const uint8_t *b, int n) {         // AX25Frame(bytes:) succeeds
    int i = 0, na = 0;
    for (;;) {
        if (i + 7 > n || na >= 10) return 0;
        na++; int last = b[i + 6] & 1; i += 7; if (last) break;
    }
    if (na < 2 || i >= n) return 0;
    uint8_t c = b[i++];
    if ((c & 1) == 0 || (c & 0xEF) == 0x03) { if (i >= n) return 0; }
    return 1;
}

typedef struct { uint8_t b[400]; int n; long t; int path, slicer; } Rec;
static Rec recent[256]; static int nrecent = 0;


// ---- Missed-frame analysis (-T truth.txt): every slicer's tone stream is kept; for each truth frame
// that no slicer decoded, each stream near the frame is aligned with the true bits (edit distance,
// free start and end) and the best slicer's substitutions and insertions/deletions are reported.
static const char *T_FILE = NULL;
typedef struct { uint8_t *tone; int32_t *t; long n, cap; } Stream;
static Stream ST[2][MAXS];
typedef struct { uint8_t b[400]; int n; long t; int fate; long dupt; } Dec;
static Dec *DEC; static long ndec = 0, capdec = 0;
static void st_push(Stream *s, int tone, long t) {
    if (s->n == s->cap) { s->cap = s->cap ? 2 * s->cap : 1 << 16; s->tone = realloc(s->tone, s->cap); s->t = realloc(s->t, 4 * s->cap); }
    s->tone[s->n] = tone; s->t[s->n] = (int32_t)t; s->n++;
}
static int truth_bits(const uint8_t *body, int n, uint8_t *R) {   // flag + stuffed frame + flag
    static const uint8_t F[8] = {0,1,1,1,1,1,1,0}; int m = 0;
    memcpy(R, F, 8); m = 8; m += stuffed_raw(body, n, R + 8); memcpy(R + m, F, 8); return m + 8;
}
// semi-global alignment of truth T (L) inside stream bits B (W); returns cost, sets subs and indels
static int align(const uint8_t *T, int L, const uint8_t *B, int W, int *subs, int *indels) {
    static int c0[20000], c1[20000], s0[20000], s1[20000], d0[20000], d1[20000];
    for (int j = 0; j <= W; j++) { c0[j] = 0; s0[j] = 0; d0[j] = 0; }
    for (int i = 1; i <= L; i++) {
        c1[0] = i; s1[0] = 0; d1[0] = i;
        for (int j = 1; j <= W; j++) {
            int sub = T[i - 1] != B[j - 1];
            int best = c0[j - 1] + sub, bs = s0[j - 1] + sub, bd = d0[j - 1];
            int a = c0[j] + 1, b = c1[j - 1] + 1;
            if (a < best || (a == best && d0[j] + 1 < bd)) { best = a; bs = s0[j]; bd = d0[j] + 1; }
            if (b < best || (b == best && d1[j - 1] + 1 < bd)) { best = b; bs = s1[j - 1]; bd = d1[j - 1] + 1; }
            c1[j] = best; s1[j] = bs; d1[j] = bd;
        }
        memcpy(c0, c1, (W + 1) * sizeof(int)); memcpy(s0, s1, (W + 1) * sizeof(int)); memcpy(d0, d1, (W + 1) * sizeof(int));
    }
    int bj = 0; for (int j = 1; j <= W; j++) if (c0[j] < c0[bj] || (c0[j] == c0[bj] && d0[j] < d0[bj])) bj = j;
    *subs = s0[bj]; *indels = d0[bj]; return c0[bj];
}
static void missed_analysis(int np, int ns, int fs, const double *gains, int *filt) {
    FILE *f = fopen(T_FILE, "r"); if (!f) { perror(T_FILE); return; }
    char line[2000]; double offs[2000]; int no = 0, nmiss = 0;
    typedef struct { double t; uint8_t b[400]; int n; } TF; static TF tf[2000]; int nt = 0;
    while (fgets(line, sizeof line, f) && nt < 2000) {
        char *h = strchr(line, ' '); if (!h) continue; tf[nt].t = atof(line); h++;
        int n = 0; while (h[0] && h[1] && h[0] != '\n') { unsigned v; sscanf(h, "%2x", &v); tf[nt].b[n++] = v; h += 2; }
        tf[nt].n = n; nt++;
    }
    fclose(f);
    int found[2000] = {0};
    for (int i = 0; i < nt; i++) for (long d = 0; d < ndec; d++)
        if (DEC[d].n == tf[i].n && !memcmp(DEC[d].b, tf[i].b, tf[i].n) && fabs(DEC[d].t / (double)fs - tf[i].t) < 0.3) {
            found[i] = 1; if (no < 2000) offs[no++] = DEC[d].t / (double)fs - tf[i].t; break; }
    for (int i = 0; i < nt; i++) if (found[i]) {
        int rep = 0, why = -1; double dt = 0;
        for (long d = 0; d < ndec; d++) if (DEC[d].n == tf[i].n && !memcmp(DEC[d].b, tf[i].b, tf[i].n) && fabs(DEC[d].t / (double)fs - tf[i].t) < 0.3) {
            if (DEC[d].fate == 0) rep = 1; else if (why < 0) { why = DEC[d].fate; dt = (DEC[d].t - DEC[d].dupt) / (double)fs; } }
        if (!rep) printf("  decoded but not reported: %7.2f s %3d bytes, %s %.2f s\n", tf[i].t, tf[i].n,
                         why == 1 ? "duplicate of a frame decoded" : "AX.25 check failed", why == 1 ? dt : 0.0);
    }
    printf("\n");
    {   // reported frames that are not in the truth: are they copies of another reported frame?
        long extra = 0, extraCopy = 0;
        for (long d = 0; d < ndec; d++) if (DEC[d].fate == 0) {
            int in = 0; for (int i = 0; i < nt && !in; i++) in = DEC[d].n == tf[i].n && !memcmp(DEC[d].b, tf[i].b, tf[i].n) && fabs(DEC[d].t / (double)fs - tf[i].t) < 0.3;
            if (in) continue;
            extra++; double near = 1e9;
            for (long e = 0; e < ndec; e++) if (e != d && DEC[e].fate == 0 && DEC[e].n == DEC[d].n && !memcmp(DEC[e].b, DEC[d].b, DEC[d].n))
                if (fabs((double)(DEC[e].t - DEC[d].t) / fs) < fabs(near)) near = (double)(DEC[e].t - DEC[d].t) / fs;
            if (fabs(near) < 3) extraCopy++;
            printf("  reported, not in Dire Wolf: %7.2f s %3d bytes%s", DEC[d].t / (double)fs, DEC[d].n, fabs(near) < 3 ? "" : "\n");
            if (fabs(near) < 3) printf(", same bytes reported %+.2f s away\n", near);
        }
        printf("  reported frames not in Dire Wolf's: %ld, of them with a reported copy within 3 s: %ld\n", extra, extraCopy);
    }
    // median offset between our closing flag and Dire Wolf's time stamp
    for (int i = 1; i < no; i++) for (int j = i; j > 0 && offs[j] < offs[j - 1]; j--) { double x = offs[j]; offs[j] = offs[j - 1]; offs[j - 1] = x; }
    double off = no ? offs[no / 2] : 0;
    printf("\n  truth %d frames, decoded by WaveDeck %d, missed %d (time offset %.3f s)\n", nt, no, nt - no, off);
    long cls[6] = {0}; static uint8_t T[MAXRAW + 32], B[20000];
    for (int i = 0; i < nt; i++) {
        if (found[i]) continue;
        nmiss++;
        int L = truth_bits(tf[i].b, tf[i].n, T);
        long tend = (long)((tf[i].t + off) * fs), t0 = tend - (long)((L / 1200.0 + 0.15) * fs), t1 = tend + (long)(0.15 * fs);
        int bc = 1 << 30, bsub = 0, bind = 0, bp = 0, bk = 0, second = 1 << 30;
        for (int p = 0; p < np; p++) for (int k = 0; k < ns; k++) {
            Stream *s = &ST[p][k]; long a = 0, b = s->n;
            long lo = 0, hi = s->n; while (lo < hi) { long m = (lo + hi) / 2; if (s->t[m] < t0) lo = m + 1; else hi = m; } a = lo;
            lo = a; hi = s->n; while (lo < hi) { long m = (lo + hi) / 2; if (s->t[m] < t1) lo = m + 1; else hi = m; } b = lo;
            if (a < 1 || b - a < 10 || b - a > 19000) continue;
            int W = 0; for (long j = a; j < b; j++) B[W++] = s->tone[j] == s->tone[j - 1];
            int sub, ind, c = align(T, L, B, W, &sub, &ind);
            if (c < bc) { second = bc; bc = c; bsub = sub; bind = ind; bp = filt[p]; bk = k; } else if (c < second) second = c;
        }
        int cl = bind == 0 ? (bsub <= 2 ? 0 : bsub <= 6 ? 1 : 2) : (bind <= 2 && bsub <= 4 ? 3 : bind <= 2 ? 4 : 5);
        cls[cl]++;
        printf("  %7.2f s %3d bytes  best p%d g%+.1f: %3d errors (%d substitutions, %d insertions/deletions)  next slicer %d\n",
               tf[i].t, tf[i].n, bp, gains[bk], bc, bsub, bind, second);
    }
    printf("  missed frames by the best slicer's errors: subs only <=2: %ld, 3-6: %ld, >6: %ld; 1-2 indels with <=4 subs: %ld; 1-2 indels, more subs: %ld; >2 indels: %ld\n",
           cls[0], cls[1], cls[2], cls[3], cls[4], cls[5]);
}

int main(int argc, char **argv) {
    const char *file = NULL; double gains[MAXS] = {-3, -1.5, 0, 1.5, 3, 4.5, 6, 7.5, 9}; int ng = 9;
    int useRaw = 1, useBp = 1, verbose = 0; double kpll = 0.3, wins = 1.125e-3, decs = 0.5;
    for (int a = 1; a < argc; a++) {
        if (!strcmp(argv[a], "-g")) { ng = 0; char *s = strtok(argv[++a], ","); while (s) { gains[ng++] = atof(s); s = strtok(NULL, ","); } }
        else if (!strcmp(argv[a], "-p")) { a++; useRaw = strcmp(argv[a], "bp") != 0; useBp = strcmp(argv[a], "raw") != 0; }
        else if (!strcmp(argv[a], "-v")) verbose = 1;
        else if (!strcmp(argv[a], "-s")) R_SINGLE = 1;
        else if (!strcmp(argv[a], "-U")) R_UI = 1;
        else if (!strcmp(argv[a], "-u")) R_UI = 0;
        else if (!strcmp(argv[a], "-a")) A_ON = 1;
        else if (!strcmp(argv[a], "-l")) R_SLIP = atoi(argv[++a]);
        else if (!strcmp(argv[a], "-r")) { R_MAXF = atoi(argv[++a]); R_TRIES = atoi(argv[++a]); R_ON = R_MAXF > 0; }
        else if (!strcmp(argv[a], "-k")) kpll = atof(argv[++a]);
        else if (!strcmp(argv[a], "-I")) C_INTERP = 1;
        else if (!strcmp(argv[a], "-T")) T_FILE = argv[++a];
        else if (!strcmp(argv[a], "-W")) DUP_FRAC = atof(argv[++a]);
        else if (!strcmp(argv[a], "-H")) C_HYST = atof(argv[++a]);
        else if (!strcmp(argv[a], "-D")) C_DEB = atof(argv[++a]);
        else if (!strcmp(argv[a], "-L")) { C_KL = atof(argv[++a]); C_KS = atof(argv[++a]); }
        else if (!strcmp(argv[a], "-M")) C_LOCK = atoi(argv[++a]);
        else if (!strcmp(argv[a], "-w")) wins = atof(argv[++a]) * 1e-3;
        else if (!strcmp(argv[a], "-d")) decs = atof(argv[++a]);
        else file = argv[a];
    }
    FILE *f = fopen(file, "rb"); if (!f) { perror(file); return 1; }
    uint8_t hdr[12];
    if (fread(hdr, 1, 12, f) != 12 || memcmp(hdr, "RIFF", 4)) { fprintf(stderr, "not a WAV file\n"); return 1; }
    int fs = 0, ch = 1, bits = 16; long dataLen = 0;
    for (;;) {                                         // walk the RIFF chunks
        uint8_t c[8]; if (fread(c, 1, 8, f) != 8) { fprintf(stderr, "no data\n"); return 1; }
        uint32_t len = c[4] | c[5] << 8 | c[6] << 16 | (uint32_t)c[7] << 24;
        if (!memcmp(c, "fmt ", 4)) { uint8_t b[64]; if (len > sizeof b || fread(b, 1, len, f) != len) { fprintf(stderr, "bad fmt chunk\n"); return 1; } ch = b[2] | b[3] << 8; fs = b[4] | b[5] << 8 | b[6] << 16 | b[7] << 24; bits = b[14]; }
        else if (!memcmp(c, "data", 4)) { dataLen = len; break; }
        else fseek(f, len + (len & 1), SEEK_CUR);
    }
    if (bits != 16) { fprintf(stderr, "16-bit only\n"); return 1; }
    int16_t *pcm = malloc(dataLen);
    dataLen = (long)fread(pcm, 1, dataLen, f); fclose(f);
    long frames = dataLen / (2 * ch);

    Path P[2]; int np = 0;
    for (int p = 0; p < 2; p++) {
        if ((p == 0 && !useRaw) || (p == 1 && !useBp)) continue;
        Path *q = &P[np++]; memset(q, 0, sizeof *q); q->filtered = p;
        if (p) fir_init(&q->fir, fs);
        int win = (int)lround(fs * wins); if (win < 2) win = 2;
        corr_init(&q->m, 1200, fs, win); corr_init(&q->s, 2200, fs, win);
        q->mp = q->sp = 1e-6f; q->att = 0.3f; q->dec = (float)exp(-1.0 / (decs * fs));
        q->ns = ng;
        for (int k = 0; k < ng; k++) { Slicer *s = &q->sl[k]; memset(s, 0, sizeof *s); s->gain = (float)pow(10, gains[k] / 20); s->step = 1200.0 / fs; s->lastTone = 1; }
    }
    long total = 0, byPath[2] = {0}, bySlicer[MAXS] = {0}, window = (long)fs * 2;
    uint8_t out[512];
    for (long t = 0; t < frames; t++) {
        float x = 0; for (int c = 0; c < ch; c++) x += pcm[t * ch + c]; x = x / ch / 32768.0f;
        for (int p = 0; p < np; p++) {
            Path *q = &P[p];
            float in = q->filtered ? fir_proc(&q->fir, x) : x;
            float m = corr_proc(&q->m, in), s = corr_proc(&q->s, in);
            q->mp = m > q->mp ? q->mp + q->att * (m - q->mp) : q->mp * q->dec;
            q->sp = s > q->sp ? q->sp + q->att * (s - q->sp) : q->sp * q->dec;
            float mn = m / fmaxf(q->mp, 1e-6f), sn = s / fmaxf(q->sp, 1e-6f);
            for (int k = 0; k < q->ns; k++) {
                Slicer *sl = &q->sl[k];
                float v = mn - sl->gain * sn; int now = v > 0;
                if (!C_INTERP && !C_HYST && !C_DEB && !C_LOCK) {
                    if (now != sl->level) { sl->phase -= kpll * (sl->phase - 0.5); sl->level = now; }
                } else {
                    // age of the last zero crossing, in samples before this one
                    if ((v > 0) != (sl->vprev > 0)) sl->zage = C_INTERP ? v / (v - sl->vprev) : 0;
                    else sl->zage += 1;
                    sl->vprev = v; sl->level = now;
                    int cs = C_HYST > 0 ? (v > C_HYST ? 1 : v < -C_HYST ? 0 : sl->cstate) : now;
                    if (cs != sl->cstate) { sl->cstate = cs; sl->pend = 1; sl->pendN = 0; }
                    if (sl->pend && ++sl->pendN > (long)(C_DEB * fs / 1200.0)) {
                        sl->pend = 0;
                        double e = sl->phase - sl->zage * sl->step - 0.5;
                        e -= floor(e + 0.5);                                    // to -0.5 .. 0.5
                        int locked = C_LOCK == 1 ? sl->preamble
                                   : C_LOCK == 2 ? __builtin_popcount(sl->ghist & 0xFFFF) >= 13 : 0;
                        double k = C_LOCK ? (locked ? C_KL : C_KS) : kpll;
                        sl->ghist = sl->ghist << 1 | (fabs(e) < 0.2); C_edges++;
                        sl->phase -= k * e;
                    }
                }
                sl->phase += sl->step;
                if (sl->phase < 1) continue;
                sl->phase -= 1;
                int tone = sl->level, bit = tone == sl->lastTone; sl->lastTone = tone;
                if (T_FILE) st_push(&ST[p][k], tone, t);
                if (sl->nraw < MAXRAW) { sl->tone[sl->nraw] = tone; sl->margin[sl->nraw] = fabsf(v); sl->nraw++; }
                else sl->overflow = 1;
                int n = h_proc(&sl->h, bit, out), wasRepair = 0;
                if (sl->h.flag) {
                    if (!n && A_ON && sl->preamble && !sl->overflow && sl->nraw - 8 >= 18 * 8) {
                        Seg *g = sl->seg; if (!g) g = sl->seg = calloc(1, sizeof(Seg));
                        g->n = sl->nraw - 8; memcpy(g->tone, sl->tone, g->n); memcpy(g->margin, sl->margin, g->n * sizeof(float));
                        g->prev = sl->prevTone; g->t = t; g->pending = 1;
                        for (int r = 0; r < ntruth; r++) if (labs(truths[r].t - t) < fs / 20) { analyse(g, &truths[r]); g->pending = 0; break; }
                    }
                    if (!n && R_ON && sl->preamble && !sl->overflow) { n = repair(sl, out); wasRepair = n > 0; }
                    // gate for the next frame: three flags within 120 bits (the preamble)
                    HDLC *h = &sl->h; if (h->nflags == 8) { memmove(h->flags, h->flags + 1, 7 * sizeof(long)); h->nflags = 7; }
                    h->flags[h->nflags++] = h->bitno;
                    int recent = 0; for (int r = 0; r < h->nflags; r++) if (h->bitno - h->flags[r] <= 120) recent++;
                    sl->preamble = recent >= 3;
                    sl->nraw = 0; sl->overflow = 0; sl->prevTone = tone;
                }
                if (!n) continue;
                if (A_ON && !wasRepair) {
                    Truth *tr = &truths[ntruth < 16 ? ntruth++ : (memmove(truths, truths + 1, 15 * sizeof(Truth)), 15)];
                    memcpy(tr->b, out, n); tr->n = n; tr->t = t;
                    for (int pp = 0; pp < np; pp++) for (int kk = 0; kk < P[pp].ns; kk++) {
                        Seg *g = P[pp].sl[kk].seg;
                        if (g && g->pending && labs(g->t - t) < fs / 20) { analyse(g, tr); g->pending = 0; }
                    }
                }
                // isNew: drop entries older than 2 s, then look for the same bytes
                int w = 0; for (int r = 0; r < nrecent; r++) if (t - recent[r].t <= window) recent[w++] = recent[r];
                nrecent = w; int dup = 0;
                long dwin = DUP_FRAC > 0 ? (long)(DUP_FRAC * (n + 2) * 8 / 1200.0 * fs) : window;
                long dupt = -1;
                for (int r = 0; r < nrecent; r++) if (recent[r].n == n && t - recent[r].t <= dwin && !memcmp(recent[r].b, out, n)) { dup = 1; dupt = recent[r].t; break; }
                if (T_FILE) { if (ndec == capdec) { capdec = capdec ? 2 * capdec : 4096; DEC = realloc(DEC, capdec * sizeof(Dec)); }
                              memcpy(DEC[ndec].b, out, n); DEC[ndec].n = n; DEC[ndec].t = t; DEC[ndec].dupt = dupt;
                              DEC[ndec].fate = dup ? 1 : !ax25_ok(out, n) ? 2 : 0; ndec++; }
                if (dup) continue;
                if (nrecent < 256) { memcpy(recent[nrecent].b, out, n); recent[nrecent].n = n; recent[nrecent].t = t; nrecent++; }
                if (!ax25_ok(out, n)) continue;
                total++; byPath[q->filtered]++; bySlicer[k]++;
                if (verbose) {
                    printf("%7.2f s p%d g%+.1f %s ", (double)t / fs, q->filtered, gains[k], wasRepair ? "R" : "-");
                    for (int i = 7; i < 13; i++) if ((out[i] >> 1) != ' ') putchar(out[i] >> 1);
                    printf("-%d>", (out[13] >> 1) & 15);
                    for (int i = 0; i < 6; i++) if ((out[i] >> 1) != ' ') putchar(out[i] >> 1);
                    { int i = 0; while (i + 7 <= n && !(out[i + 6] & 1)) i += 7; i += 7 + 2; putchar(' '); putchar('|');
                      for (; i < n; i++) putchar(out[i] >= 32 && out[i] < 127 ? out[i] : '.'); }
                    putchar('\n');
                }
            }
        }
    }
    printf("%ld frames", total);
    if (R_ON) printf("  [repair attempts %ld, frames repaired %ld, of them slips %ld]", repairAttempts, repaired, slipRepaired);
    if (np == 2) printf("  (first found by: unfiltered %ld, band-pass %ld)", byPath[0], byPath[1]);
    if (A_ON) {
        printf("\n  failed segments matched to a decoded frame: %ld, bit slips (length differs): %ld\n  bit errors:", A_n, A_len_mismatch);
        for (int e = 0; e < 12; e++) printf(" %s%d:%ld", e == 11 ? ">" : "", e == 11 ? 10 : e, A_hist[e]);
        printf("\n  rank of the least reliable error among all bits (<3, <6, <12, <24, more):");
        for (int e = 0; e < 6; e++) printf("\n    %d errors: %ld %ld %ld %ld %ld", e + 1, A_rank[e][0], A_rank[e][1], A_rank[e][2], A_rank[e][3], A_rank[e][4]);
    }
    if (T_FILE) { int filt[2]; for (int p = 0; p < np; p++) filt[p] = P[p].filtered; missed_analysis(np, ng, fs, gains, filt); }
    printf("\n  first found by slicer:");
    for (int k = 0; k < ng; k++) printf(" %+.1f:%ld", gains[k], bySlicer[k]);
    printf("\n");
    return 0;
}
