/*
 * appkey.c -- the lobby's handoff (from M.U.L.E.'s src/net.c). The FujiNet
 * lobby keeps its keys under creator 1, app 1:
 *   key 0     the player's name, shared by every FujiNet game
 *   key 0x16  FujiNet F1 Racer's server: tcp://host:port/?table=id
 * Without them we ask for a name and list the default server's rooms; the
 * room picked goes back in that key, so a reboot sits down there again.
 */
#include <string.h>
#include "game.h"
#include "config.h"
#include "nstrans.h"

#if defined(__ATARI__) && !defined(__ATARI5200__)
/* The Atari asks FujiNet itself (fujinet-lib's calls, without the library:
 * the program has no room for it): device $70, OPEN ($DC) with which key
 * and whether to read or write, then READ ($DD: two bytes of length, 64 of
 * key) or WRITE ($DE: 64 bytes, the length in the aux bytes). */
#define OWN_APPKEYS
#define DCB ((volatile uint8_t *)0x0300)
static uint8_t sio(uint8_t cmd, uint8_t dir, void *buf, uint8_t n, uint8_t aux)
{
    DCB[0] = 0x70;
    DCB[1] = 1;
    DCB[2] = cmd;
    DCB[3] = dir;
    DCB[4] = (uint8_t)(uint16_t)buf;
    DCB[5] = (uint16_t)buf >> 8;
    DCB[6] = 15;
    DCB[7] = 0;
    DCB[8] = n;
    DCB[9] = 0;
    DCB[10] = aux;
    DCB[11] = 0;
    asm("jsr $E459");           /* SIOV */
    return DCB[3] < 128;
}

static uint8_t ak_open(uint8_t key, uint8_t mode)
{
    static uint8_t id[6];
    id[0] = 1;                  /* creator 1 (two bytes), app 1 */
    id[1] = 0;
    id[2] = 1;
    id[3] = key;
    id[4] = mode;
    id[5] = 0;
    return sio(0xDC, 0x80, id, 6, 0);
}
#elif defined(__ATARI5200__) || defined(__ATARI7800__) || defined(__NES__) || defined(__SMS__)
/* The 5200, the 7800, the NES and the Master System ask their cartridge (src/atari5200/nsbox.c,
 * src/atari7800/nsbox.c, src/nes/nsbox.c). */
#define BOX_APPKEYS
uint8_t __fastcall__ box_key_open(uint8_t key, uint8_t mode);
uint8_t __fastcall__ box_key_read(uint8_t *buf);
uint8_t __fastcall__ box_key_write(const uint8_t *buf, uint8_t n);
#else
#include "fujinet-fuji.h"
#endif

#ifdef ATARI48                  /* (an overlay: menus.c) */
#pragma code-name ("OVLCODE")
#pragma rodata-name ("OVLRODATA")
#endif

#define AK_CREATOR 1
#define AK_APP     1
#define AK_NAME    0
#define AK_SERVER  F1_APPKEY

#ifdef __CC65__
#pragma bss-name (push, "BSS2")     /* low memory: it is free */
#endif
char my_name[NAME_LEN + 1];
char srv_host[61];
uint16_t srv_port;
char srv_table[ROOM_LEN + 1];

static uint8_t akbuf[68];
#ifdef __CC65__
#pragma bss-name (pop)
#endif

/* The buffer is zeroed first: an unset key can read back as zeros. */
static uint8_t ak_read(uint8_t key)
{
    uint16_t count = 0;
    uint8_t ok;
    memset(akbuf, 0, sizeof(akbuf));
#ifdef NO_APPKEYS                       /* a test build: no lib code */
    (void)count;
    (void)ok;
    return 0;
#else
    nst_pause();
#ifdef OWN_APPKEYS
    ok = ak_open(key, 0) && sio(0xDD, 0x40, akbuf, 66, 0);
    count = akbuf[0] | (uint16_t)akbuf[1] << 8;
    memmove(akbuf, akbuf + 2, 64);
#elif defined(BOX_APPKEYS)
    ok = box_key_open(key, 0);
    if (ok)
        count = box_key_read(akbuf);
#else
    fuji_set_appkey_details(AK_CREATOR, AK_APP, DEFAULT);
    ok = fuji_read_appkey(key, &count, akbuf);
#endif
    nst_resume();
    if (!ok)
        return 0;
    if (count > 64)
        count = 64;
    akbuf[count] = 0;
    return (uint8_t)count;
#endif
}


static void ak_write(uint8_t key, uint8_t n)
{
#ifdef NO_APPKEYS
    (void)key;
    (void)n;
#else
    nst_pause();
#ifdef OWN_APPKEYS
    if (ak_open(key, 1))
        sio(0xDE, 0x80, akbuf, 64, n);
#elif defined(BOX_APPKEYS)
    if (box_key_open(key, 1))
        box_key_write(akbuf, n);
#else
    fuji_set_appkey_details(AK_CREATOR, AK_APP, DEFAULT);
    fuji_write_appkey(key, n, akbuf);
#endif
    nst_resume();
#endif
}

/* "tcp://host:port/?table=id" (or host:port): the host, the port, the table
 * (letters and digits). False if there is no host. */
static uint8_t parse(const char *u)
{
    const char *p = strstr(u, "://");
    uint8_t n = 0;
    char c;
    p = p ? p + 3 : u;
    while (*p && *p != ':' && *p != '/' && *p != '?' && n < 60)
        srv_host[n++] = *p++;
    srv_host[n] = 0;
    srv_port = 0;
    if (*p == ':')
        while (*++p >= '0' && *p <= '9')
            srv_port = srv_port * 10 + (*p - '0');
    if (!srv_port)
        srv_port = F1_PORT;
    srv_table[0] = 0;
    p = strstr(p, "table=");
    if (p) {
        p += 6;
        for (n = 0; n < ROOM_LEN; ++n) {
            c = *p++;
            if (c >= 'A' && c <= 'Z')
                c += 32;
            if (!((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')))
                break;
            srv_table[n] = c;
        }
        srv_table[n] = 0;
    }
    return srv_host[0] != 0;
}

void appkey_load(void)
{
    uint8_t n, k = 0;
    char c;
    if (ak_read(AK_NAME)) {
        for (n = 0; akbuf[n] && k < NAME_LEN; ++n) {
            c = akbuf[n];
            if (c >= 'a' && c <= 'z')
                c -= 32;
            if ((c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'))
                my_name[k++] = c;
        }
    }
    my_name[k] = 0;
    if (ak_read(AK_SERVER) > 4 && parse((char *)akbuf))
        return;
    parse(DEFAULT_SERVER);
    srv_table[0] = 0;
}


void appkey_save_name(void)
{
    memset(akbuf, 0, sizeof(akbuf));
    strcpy((char *)akbuf, my_name);
    ak_write(AK_NAME, strlen(my_name));
}

void appkey_save_room(void)
{
    char port[6], *p, *q = port + 5;
    uint16_t v = srv_port;
    *q = 0;
    do {
        *--q = '0' + v % 10;
        v /= 10;
    } while (v);
    memset(akbuf, 0, sizeof(akbuf));
    p = add((char *)akbuf, "tcp://");
    p = add(p, srv_host);
    p = add(p, ":");
    p = add(p, q);
    p = add(p, "/?table=");
    p = add(p, srv_table);
    ak_write(AK_SERVER, (uint8_t)(p - (char *)akbuf));
}

void appkey_clear_room(void)
{
    memset(akbuf, 0, sizeof(akbuf));
    ak_write(AK_SERVER, 0);
    srv_table[0] = 0;
}
