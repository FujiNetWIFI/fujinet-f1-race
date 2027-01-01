/*
 * nsbox.c -- the link to the server on the Master System: an N: TCP socket
 * on the FujiNet cartridge, its mailbox driven by hand and never waited on
 * while a race runs (the NES's src/nes/nsbox.s and nsbox.c, in C: the
 * mailbox is the same one at another address; FujiNet Golf's
 * src/sms/nstrans.c is where its steps come from).
 *
 * The mailbox is at B000h-BFFFh whatever is in slot 2: a register is set
 * by a store to B500h + its number; each store to B700h adds a byte to
 * the request (each parameter its size, then its value, low byte first;
 * then the data). A sequence number different from the last one
 * acknowledged launches it; when ACKSEQ (B400h) has caught up, the reply
 * is at B000h, its length at B404h.
 *
 * A step (one a call of ns_frame, when no bytes wait to be taken apart) is
 * one of: what was launched is looked at, and if it is done, taken; a WRITE
 * of the frames queued (it goes first); else a STATUS, whose reply says how
 * many bytes wait and whether the socket is up, and then a READ of exactly
 * that many, 255 at most (never a blind read). The bytes are taken apart
 * where they lie, in the reply's window: nothing more is launched until
 * they all are.
 */
#ifndef TEST_NO_NET
#include <string.h>
#include "sms.h"
#include "plat.h"
#include "nstrans.h"

#define MB_REPLY    ((volatile uint8_t *)0xB000)
#define MB_ACKSEQ   (*(volatile uint8_t *)0xB400)
#define MB_ERR      (*(volatile uint8_t *)0xB402)
#define MB_REPLYCMD (*(volatile uint8_t *)0xB403)
#define MB_RXLEN_LO (*(volatile uint8_t *)0xB404)
#define MB_RXLEN_HI (*(volatile uint8_t *)0xB405)
#define MB_REG(reg) (*(volatile uint8_t *)(0xB500 + (reg)))
#define MB_TX       (*(volatile uint8_t *)0xB700)
#define RTCLOK      (*(volatile uint8_t *)&frame_count)     /* sixtieths of a second */

#define R_DEVICE   0x00
#define R_CMD      0x01
#define R_NPARAM   0x02
#define R_DATA_RST 0x05
#define R_SEQ      0x10
#define DEV_FUJI   0x70
#define DEV_NET    0x71         /* N1: */
#define C_STATUS   0x53
#define C_READ     0x52
#define C_WRITE    0x57
#define ACK        0x06
#define WAIT_MAX   240          /* frames for a reply (four seconds) */
#define DOWN_AFTER 60           /* statuses running that said the socket is shut */
#define WRITE_TRIES 10
#define FMAX 136                /* a frame from the server, at most (its sum too) */
#define TMAX 24                 /* ...and one of ours */
#define QMAX 96                 /* frames of ours as they go, waiting to be written */

enum { T_IDLE, T_STATUS, T_READ, T_WRITE };

uint8_t ns_fbuf[FMAX];          /* the frame coming in, decoded */
uint8_t ns_tbuf[TMAX + 2];      /* the frame going out: type, payload (ns_send adds its sum) */
uint8_t ns_taken;               /* bytes taken apart, mod 256 */
uint8_t ns_budget;              /* ns_frame takes at most this many bytes a call */
uint8_t ns_on, ns_hold;
static uint8_t st, seq, stale, started, polled, down, wtries, lost, garbled;
static uint8_t rlen, rpos;      /* the read's bytes in the reply's window */
static uint8_t dlen, drem, dzero, dbad;     /* the frame being decoded */
static uint8_t qbuf[QMAX], qlen, tlen;      /* frames queued; how many of their bytes the write going has */

static void request(uint8_t cmd, uint8_t n16, uint8_t param, const uint8_t *data, uint8_t n)
{
    MB_REG(R_DATA_RST) = 0;
    MB_REG(R_DEVICE) = DEV_NET;
    MB_REG(R_CMD) = cmd;
    MB_REG(R_NPARAM) = 0;
    if (n16) {
        MB_TX = 2;
        MB_TX = param;
        MB_TX = 0;
        MB_REG(R_NPARAM) = 1;
    }
    while (n--)
        MB_TX = *data++;
    /* the cartridge's sequence, not ours; never the number of one that
     * timed out (its reply may yet come, and would be taken for this one's) */
    seq = MB_ACKSEQ + 1;
    if (!seq)
        seq = 1;
    if (seq == stale && !++seq)
        seq = 1;
    MB_REG(R_SEQ) = seq;
    started = RTCLOK;
}

/* 0 not done yet, 1 an ACK, 2 failed (or no answer in time) */
static uint8_t collect(void)
{
    if (MB_ACKSEQ != seq) {
        if ((uint8_t)(RTCLOK - started) < WAIT_MAX)
            return 0;
        stale = seq;
        return 2;
    }
    return (MB_ERR == 0 && MB_REPLYCMD == ACK) ? 1 : 2;
}

static void start_write(void)
{
    request(C_WRITE, 1, tlen, qbuf, tlen);
    st = T_WRITE;
}

/* One look at the mailbox: what finished is taken, and the next begun. */
static void step(void)
{
    uint8_t got, want;
    if (st != T_IDLE) {
        got = collect();
        if (!got)
            return;
        switch (st) {
        case T_STATUS:
            st = T_IDLE;
            if (got != 1)
                break;
            if (MB_REPLY[2])
                down = 0;
            else if (down < 255)
                ++down;
            want = MB_REPLY[1] ? 255 : MB_REPLY[0];
            if (want && !ns_hold) {
                request(C_READ, 1, want, 0, 0);
                st = T_READ;
                return;
            }
            break;
        case T_READ:
            st = T_IDLE;
            if (got == 1) {
                rlen = MB_RXLEN_HI ? 255 : MB_RXLEN_LO;
                rpos = 0;
            } else {
                garbled = 1;    /* the bytes are gone: the credit goes short */
            }
            return;             /* (the bytes first) */
        case T_WRITE:
            st = T_IDLE;
            if (got != 1 && !ns_hold && ++wtries < WRITE_TRIES) {
                start_write();  /* the same again */
                return;
            }
            if (got != 1)
                lost = 1;
            qlen -= tlen;       /* (frames queued meanwhile stay) */
            memmove(qbuf, qbuf + tlen, qlen);
            tlen = 0;
            break;
        }
    }
    if (ns_hold)
        return;
    if (qlen) {
        tlen = qlen;
        wtries = 0;
        start_write();
        return;
    }
    got = RTCLOK;
    if (polled != got) {        /* once a frame at most */
        polled = got;
        request(C_STATUS, 0, 0, 0, 0);
        st = T_STATUS;
    }
}

void ns_reset(void)
{
    st = T_IDLE;
    rlen = rpos = 0;
    dlen = drem = dzero = dbad = 0;
    qlen = tlen = 0;
    down = lost = garbled = ns_hold = 0;
    ns_taken = 0;
    ns_budget = 255;
    polled = RTCLOK - 1;
}

uint8_t ns_quiet(void)
{
    return st == T_IDLE;
}

/* the mailbox's next step, if no bytes wait to be taken apart */
void ns_idle(void)
{
    if (ns_on && rpos >= rlen)
        step();
}

/* A 0 by itself: it ends whatever came before. */
void ns_zero(void)
{
    if (qlen < QMAX)
        qbuf[qlen++] = 0;
}

/* Send the frame in ns_tbuf (n bytes: type, payload): its Fletcher sum
 * after it, the whole in COBS, a 0 to end it, into the queue. 0: no room
 * now (or the link is gone): nothing of it is queued. */
uint8_t ns_send(uint8_t n)
{
    uint8_t i, one = 0, two = 0, c, code, at, *q;
    if (!ns_on || n > TMAX || (uint8_t)(qlen + n + 4) > QMAX)
        return 0;
    for (i = 0; i < n; ++i) {
        c = ns_tbuf[i];
        one += c;
        if (one < c)
            ++one;
        two += one;
        if (two < one)
            ++two;
    }
    ns_tbuf[n] = one == 255 ? 0 : one;
    ns_tbuf[n + 1] = two == 255 ? 0 : two;
    q = qbuf + qlen;
    at = 0;
    code = 1;
    for (i = 0; i < (uint8_t)(n + 2); ++i) {
        c = ns_tbuf[i];
        if (c) {
            q[i + 1] = c;
            ++code;
        } else {
            q[at] = code;
            at = i + 1;
            code = 1;
        }
    }
    q[at] = code;
    q[n + 3] = 0;
    qlen += n + 4;
    return 1;
}

/* the frame's end: its sum checked; its length, or 255 */
static uint8_t frame_end(void)
{
    uint8_t i, n, one = 0, two = 0, c;
    if (dbad || drem || dlen < 3)
        return 255;
    n = dlen - 2;
    for (i = 0; i < n; ++i) {
        c = ns_fbuf[i];
        one += c;
        if (one < c)
            ++one;
        two += one;
        if (two < one)
            ++two;
    }
    if (one == 255)
        one = 0;
    if (two == 255)
        two = 0;
    if (one != ns_fbuf[n] || two != ns_fbuf[n + 1])
        return 255;
    return n;
}

/* Bytes up to a frame's end (ns_budget of them at most), the COBS undone
 * as they come: 0 none yet, 255 a bad one, else its length (type and
 * payload) in ns_fbuf. With no bytes waiting, the mailbox's step. */
uint8_t ns_frame(void)
{
    uint8_t c, n, left = ns_budget;
    if (rpos >= rlen) {
        if (ns_on)
            step();
        if (rpos >= rlen)
            return 0;
    }
    while (rpos < rlen && left) {
        c = MB_REPLY[rpos++];
        ++ns_taken;
        --left;
        if (!c) {
            n = dlen || drem || dbad ? frame_end() : 0;
            dlen = drem = dzero = dbad = 0;
            if (n)
                return n;
            continue;
        }
        if (dlen >= FMAX - 1) {
            dbad = 1;           /* too long: wait for the next 0 */
            continue;
        }
        if (!drem) {
            if (dzero)
                ns_fbuf[dlen++] = 0;
            drem = c - 1;
            dzero = c < 0xFF;
        } else {
            ns_fbuf[dlen++] = c;
            --drem;
        }
    }
    return 0;
}

/* all that has come (only the race's loop rations it) */
uint8_t nst_frame(void)
{
    ns_budget = 255;
    return ns_frame();
}

uint8_t nst_send(uint8_t n)
{
    return ns_send(n);
}

uint8_t nst_lost(void)
{
    return ns_on && (lost || down >= DOWN_AFTER);
}

uint8_t nst_garbled(void)
{
    uint8_t bad = garbled;
    garbled = 0;
    return bad;
}

/* A call that is waited for: command cmd to device dev, with np parameters
 * of a byte each, then n bytes of data; secs for its answer. 1: it went,
 * and the device took it; its reply is in the mailbox. */
static uint8_t box_call(uint8_t dev, uint8_t cmd, const uint8_t *par, uint8_t np, const uint8_t *data, uint8_t n, uint8_t secs)
{
    uint8_t s, i, last, now;
    uint16_t left = (uint16_t)secs * 60;
    MB_REG(R_DATA_RST) = 0;
    MB_REG(R_DEVICE) = dev;
    MB_REG(R_CMD) = cmd;
    MB_REG(R_NPARAM) = 0;
    for (i = 0; i < np; ++i) {
        MB_TX = 1;
        MB_TX = par[i];
    }
    if (np)
        MB_REG(R_NPARAM) = np;
    for (i = 0; i < n; ++i)
        MB_TX = data[i];
    s = MB_ACKSEQ + 1;
    if (!s)
        s = 1;
    MB_REG(R_SEQ) = s;
    last = RTCLOK;
    while (MB_ACKSEQ != s) {
        now = RTCLOK;
        if (now != last) {
            last = now;
            if (!--left)
                return 0;
        }
    }
    return MB_ERR == 0 && MB_REPLYCMD == ACK;
}

/* What is launched finishes, and nothing new is (the mailbox is ours). */
static void quiesce(void)
{
    uint8_t t = RTCLOK;
    ns_hold = 1;
    ns_budget = 255;
    while (!ns_quiet() && (uint8_t)(RTCLOK - t) < 250)
        ns_frame();
}

static uint8_t open_;
static char spec[80];

/* "N:TCP://host:port/": the connection is made here (a wait, once). */
uint8_t nst_open(const char *host, uint16_t port)
{
    static const uint8_t rw[2] = { 12, 0 };     /* read and write; no translation */
    char *p = spec, num[6];
    const char *s = "N:TCP://";
    uint8_t i;
    nst_close();
    while (*s)
        *p++ = *s++;
    while (*host && p < spec + sizeof(spec) - 9)
        *p++ = *host++;
    *p++ = ':';
    i = 5;
    num[5] = 0;
    do {
        num[--i] = '0' + port % 10;
        port /= 10;
    } while (port);
    strcpy(p, num + i);
    strcat(p, "/");
    ns_reset();
    if (!box_call(DEV_NET, 'O', rw, 2, (const uint8_t *)spec, strlen(spec), 91))
        return 0;
    ns_on = open_ = 1;
    ns_zero();                  /* ends whatever came before: our first frame is clean */
    return 1;
}

void nst_close(void)
{
    if (open_) {
        quiesce();
        ns_on = open_ = 0;
        box_call(DEV_NET, 'C', 0, 0, 0, 0, 15);
        ns_hold = 0;
    }
}

/* The appkeys take the mailbox: what is launched first finishes. */
void nst_pause(void)
{
    if (open_)
        quiesce();
}

void nst_resume(void)
{
    ns_hold = 0;
}

/* ---- the appkeys (src/appkey.c) ---- */
uint8_t box_key_open(uint8_t key, uint8_t mode)
{
    static uint8_t id[6];
    id[0] = 1;                  /* creator 1 (two bytes), app 1 */
    id[1] = 0;
    id[2] = 1;
    id[3] = key;
    id[4] = mode;
    id[5] = 0;
    return box_call(DEV_FUJI, 0xDC, 0, 0, id, 6, 15);
}

/* The key's bytes to buf (64 at most): how many, or 0. (The reply has its
 * length first, two bytes.) */
uint8_t box_key_read(uint8_t *buf)
{
    uint8_t n, i;
    if (!box_call(DEV_FUJI, 0xDD, 0, 0, 0, 0, 15) || MB_RXLEN_LO < 2 || MB_REPLY[1])
        return 0;
    n = MB_REPLY[0];
    if (n > 64)
        return 0;
    for (i = 0; i < n; ++i)
        buf[i] = MB_REPLY[2 + i];
    return n;
}

uint8_t box_key_write(const uint8_t *buf, uint8_t n)
{
    return box_call(DEV_FUJI, 0xDE, 0, 0, buf, n, 15);
}
#endif
