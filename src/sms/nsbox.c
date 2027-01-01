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
 * What a race's frame runs is in nslink.asm: the mailbox's steps (a WRITE
 * of the frames queued; else a STATUS, and a READ of exactly the bytes that
 * wait, never a blind read), a frame of ours queued, the bytes that came
 * taken apart where they lie. Here: what is waited for (the socket opened
 * and shut, the appkeys).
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
#define ACK        0x06
#define DOWN_AFTER 60           /* statuses running that said the socket is shut */

/* nslink.asm: the steps a race's frame runs */
extern uint8_t ns_fbuf[];       /* the frame coming in, decoded */
extern uint8_t ns_tbuf[];       /* the frame going out: type, payload (ns_send adds its sum) */
extern uint8_t ns_taken;        /* bytes taken apart, mod 256 */
extern uint8_t ns_budget;       /* ns_frame takes at most this many bytes a call */
extern uint8_t ns_on, ns_hold, ns_lost, ns_down, ns_garbled;
void ns_reset(void);
uint8_t ns_quiet(void);
void ns_zero(void);
uint8_t ns_send(uint8_t n) __z88dk_fastcall;
uint8_t ns_frame(void);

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
    return ns_on && (ns_lost || ns_down >= DOWN_AFTER);
}

uint8_t nst_garbled(void)
{
    uint8_t bad = ns_garbled;
    ns_garbled = 0;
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
