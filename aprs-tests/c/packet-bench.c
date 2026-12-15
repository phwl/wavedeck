// packet-bench: a C copy of WaveDeck's packet receiver, for benchmarks on long recordings.
//
// It follows app/WaveDeck/Packet (PacketReceiver, AFSKDemodulator, BandPassFilter, HDLC and
// the checks of AX25Frame) step by step, with the same arithmetic types (Float for levels,
// Double for the oscillators and the bit clock). It decodes the same frames as the Python
// model of the receiver on every IC-705 recording, and a 26-minute track in a few seconds.
// It is not part of the app: when the Swift receiver changes, change this copy to match.
//
//   packet-bench file.wav [-g gains] [-p both|raw|bp] [-k pll] [-w ms] [-d s] [-v]
//     -g  slicer gains in dB, comma separated (default -3,-1.5,0,...,9)
//     -p  paths: both (default), raw (unfiltered only) or bp (band-pass only)
//     -k  bit-clock gain (default 0.3)       -w  correlator window in ms (default 1.125)
//     -d  peak decay in s (default 0.5)      -v  list each frame
// Prints the number of distinct frames as PacketReceiver reports them (duplicate window: half
// the frame's own duration, so that a frame sent twice back to back counts twice),
// and which path and slicer found each first. 16-bit WAV, any rate, channels averaged.
//
// Build: cc -O2 -o packet-bench packet-bench.c -lm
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

typedef struct { int ones, inFrame, nbits; uint8_t bits[MAXBITS]; } HDLC;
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
    if (bit) {
        if (++h->ones >= 7) { h->inFrame = 0; h->nbits = 0; return 0; }
        h_append(h, 1); return 0;
    }
    int ones = h->ones; h->ones = 0;
    if (ones == 6) { int r = h_finish(h, out); h->inFrame = 1; h->nbits = 0; return r; }
    if (ones == 5) return 0;
    h_append(h, 0); return 0;
}

typedef struct { float gain; double step, phase; int level, lastTone; HDLC h; } Slicer;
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

int main(int argc, char **argv) {
    const char *file = NULL; double gains[MAXS] = {-3, -1.5, 0, 1.5, 3, 4.5, 6, 7.5, 9}; int ng = 9;
    int useRaw = 1, useBp = 1, verbose = 0; double kpll = 0.3, wins = 1.125e-3, decs = 0.5;
    for (int a = 1; a < argc; a++) {
        if (!strcmp(argv[a], "-g")) { ng = 0; char *s = strtok(argv[++a], ","); while (s) { gains[ng++] = atof(s); s = strtok(NULL, ","); } }
        else if (!strcmp(argv[a], "-p")) { a++; useRaw = strcmp(argv[a], "bp") != 0; useBp = strcmp(argv[a], "raw") != 0; }
        else if (!strcmp(argv[a], "-v")) verbose = 1;
        else if (!strcmp(argv[a], "-k")) kpll = atof(argv[++a]);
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
                int now = (mn - sl->gain * sn) > 0;
                if (now != sl->level) { sl->phase -= kpll * (sl->phase - 0.5); sl->level = now; }
                sl->phase += sl->step;
                if (sl->phase < 1) continue;
                sl->phase -= 1;
                int tone = sl->level, bit = tone == sl->lastTone; sl->lastTone = tone;
                int n = h_proc(&sl->h, bit, out);
                if (!n) continue;
                // isNew: drop entries older than 2 s, then look for the same bytes ending within half
                // the frame's duration (the same transmission heard by another slicer)
                int w = 0; for (int r = 0; r < nrecent; r++) if (t - recent[r].t <= window) recent[w++] = recent[r];
                nrecent = w; int dup = 0; long same = (long)(0.5 * (n + 2) * 8 / 1200.0 * fs);
                for (int r = 0; r < nrecent; r++) if (recent[r].n == n && t - recent[r].t <= same && !memcmp(recent[r].b, out, n)) { dup = 1; break; }
                if (dup) continue;
                if (nrecent < 256) { memcpy(recent[nrecent].b, out, n); recent[nrecent].n = n; recent[nrecent].t = t; nrecent++; }
                if (!ax25_ok(out, n)) continue;
                total++; byPath[q->filtered]++; bySlicer[k]++;
                if (verbose) {
                    printf("%7.2f s p%d g%+.1f ", (double)t / fs, q->filtered, gains[k]);
                    for (int i = 7; i < 13; i++) if ((out[i] >> 1) != ' ') putchar(out[i] >> 1);
                    printf("-%d>", (out[13] >> 1) & 15);
                    for (int i = 0; i < 6; i++) if ((out[i] >> 1) != ' ') putchar(out[i] >> 1);
                    putchar('\n');
                }
            }
        }
    }
    printf("%ld frames", total);
    if (np == 2) printf("  (first found by: unfiltered %ld, band-pass %ld)", byPath[0], byPath[1]);
    printf("\n  first found by slicer:");
    for (int k = 0; k < ng; k++) printf(" %+.1f:%ld", gains[k], bySlicer[k]);
    printf("\n");
    return 0;
}
