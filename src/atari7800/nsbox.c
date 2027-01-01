/*
 * nsbox.c -- the 7800's link, C's side (nsbox.s has the mailbox's steps,
 * and the calls the race makes): the socket opened and closed, and the
 * appkeys, which are calls to the FujiNet cartridge that are waited for
 * (fujinet-lib's calls, without the library; the 5200's nsbox.c for the
 * 7800's mailbox). The rooms' bank (f1-a78.cfg).
 */
#ifdef __ATARI7800__

#include <string.h>
#include "nstrans.h"
#include "plat.h"

void ns_reset(void);
void ns_zero(void);
uint8_t ns_quiet(void);
uint8_t ns_frame(void);
uint8_t __fastcall__ ns_send(uint8_t n);
void __fastcall__ box_tx(uint8_t b);
void __fastcall__ box_reg(uint8_t reg, uint8_t val);
extern uint8_t ns_on, ns_hold, ns_budget;

#define MB_REPLY    ((volatile uint8_t *)0x0800)
#define MB_ACKSEQ   (*(volatile uint8_t *)0x0C00)
#define MB_ERR      (*(volatile uint8_t *)0x0C02)
#define MB_REPLYCMD (*(volatile uint8_t *)0x0C03)
#define MB_RXLEN_LO (*(volatile uint8_t *)0x0C04)
extern volatile uint8_t dsp_ticks;       /* dsp.s: sixtieths of a second */
#define RTCLOK      dsp_ticks

#define R_DEVICE   0x00
#define R_CMD      0x01
#define R_NPARAM   0x02
#define R_DATA_RST 0x05
#define R_SEQ      0x10
#define DEV_FUJI   0x70
#define DEV_NET    0x71         /* N1: */
#define ACK        0x06

/* A call that is waited for: command cmd to device dev, with np parameters
 * of a byte each, then n bytes of data; secs for its answer. 1: it went,
 * and the device took it; its reply is in the mailbox. */
uint8_t box_call(uint8_t dev, uint8_t cmd, const uint8_t *par, uint8_t np, const uint8_t *data, uint8_t n, uint8_t secs)
{
    uint8_t seq, i, last, now;
    uint16_t left = (uint16_t)secs * 60;
    box_reg(R_DATA_RST, 0);
    box_reg(R_DEVICE, dev);
    box_reg(R_CMD, cmd);
    box_reg(R_NPARAM, 0);
    for (i = 0; i < np; ++i) {
        box_tx(1);
        box_tx(par[i]);
    }
    if (np)
        box_reg(R_NPARAM, np);
    for (i = 0; i < n; ++i)
        box_tx(data[i]);
    seq = MB_ACKSEQ + 1;
    if (!seq)
        seq = 1;
    box_reg(R_SEQ, seq);
    last = RTCLOK;
    while (MB_ACKSEQ != seq) {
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
uint8_t __fastcall__ box_key_open(uint8_t key, uint8_t mode)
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
uint8_t __fastcall__ box_key_read(uint8_t *buf)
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

uint8_t __fastcall__ box_key_write(const uint8_t *buf, uint8_t n)
{
    return box_call(DEV_FUJI, 0xDE, 0, 0, buf, n, 15);
}

#endif
