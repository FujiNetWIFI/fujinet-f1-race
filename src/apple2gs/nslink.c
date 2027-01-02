/*
 * nslink.c -- the link to the server on the Apple IIgs: an N:TCP socket on
 * the FujiNet, over SmartPort: opening and closing it. link.s has what goes
 * on while it is open. (From FujiNet Golf's.)
 *
 * fujinet-lib opens the socket; then the status (bytes waiting), the read
 * and the write are the library's own sp_status_nw, sp_read_nw and
 * sp_write_nw, each a single bus transaction (its network_status sends a
 * CONTROL first).
 */
#include <string.h>
#include "nstrans.h"
#include "plat.h"
#include "fujinet-network.h"

extern uint8_t sp_network;      /* fujinet-lib's (exported, but not in its headers) */
extern uint8_t sp_payload[];
int8_t sp_status_nw(uint8_t dest, uint8_t statcode);

extern uint8_t nst_is_open, nst_gone, nst_garble;       /* link.s */
void nst_reset(void);

UI_CODE
static char dev[72];

uint8_t nst_open(const char *host, uint16_t port)
{
    char *p = dev;
    const char *s = "N:TCP://";
    uint8_t n;
    char num[6];
    nst_close();
    while (*s)
        *p++ = *s++;
    while (*host && p < dev + sizeof(dev) - 8)
        *p++ = *host++;
    *p++ = ':';
    n = 5;
    num[5] = 0;
    do {
        num[--n] = '0' + port % 10;
        port /= 10;
    } while (port);
    strcpy(p, num + n);
    strcat(p, "/");
    nst_reset();
    if (network_init() != FN_ERR_OK)
        return 0;
    if (network_open(dev, OPEN_MODE_RW, OPEN_TRANS_NONE) != FN_ERR_OK)
        return 0;
    /* a failed open answers fine here: the status tells */
    if (sp_status_nw(sp_network, 'S') || !sp_payload[2]) {
        network_close(dev);
        return 0;
    }
    nst_is_open = 1;
    nst_send(0);                /* (a 0: it ends whatever came before) */
    return 1;
}
UI_CODE_END

void nst_close(void)
{
    if (nst_is_open) {
        nst_is_open = 0;
        network_close(dev);
    }
}

uint8_t nst_lost(void)
{
    return nst_gone;
}

uint8_t nst_garbled(void)
{
    uint8_t g = nst_garble;
    nst_garble = 0;
    return g;
}

void nst_pause(void)
{
}

void nst_resume(void)
{
}

