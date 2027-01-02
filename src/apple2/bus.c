/*
 * bus.c -- what the game asks of fujinet-lib that is more than one SmartPort
 * call: a socket opened and closed, an appkey read and written. The same
 * names and packets as the library's own, without its call for every device
 * and every kind of command (1.5K: a 64K machine has no room for it).
 */
#include <string.h>
#include "plat.h"
#include "fujinet-fuji.h"
#include "fujinet-network.h"

extern uint8_t sp_network, sp_fuji_id, sp_nw_unit;
extern uint8_t sp_payload[];
extern uint16_t sp_count;
int8_t sp_status(uint8_t dest, uint8_t statcode);
int8_t sp_control(uint8_t dest, uint8_t ctrlcode);
int8_t sp_control_nw(uint8_t dest, uint8_t ctrlcode);
uint8_t sp_get_fuji_id(void);
uint8_t sp_get_network_id(void);

#define PACKET(n) (sp_payload[0] = (uint8_t)(n), sp_payload[1] = (n) >> 8)

FN_ERR network_close(const char *dev)
{
    (void)dev;
    PACKET(0);
    return sp_control_nw(sp_network, 'C');
}

UI_CODE
/* the library's own globals for fuji_set_appkey_details */
uint16_t ak_creator_id;
uint8_t ak_app_id;
enum AppKeySize ak_appkey_size;

FN_ERR network_init(void)
{
    return FN_ERR_OK;
}

FN_ERR network_open(const char *dev, uint8_t mode, uint8_t trans)
{
    if (!sp_get_network_id())
        return FN_ERR_IO_ERROR;
    sp_nw_unit = 1;
    memset(sp_payload, 0, 260);
    PACKET(258);
    sp_payload[2] = mode;
    sp_payload[3] = trans;
    strcpy((char *)sp_payload + 4, dev);
    return sp_control_nw(sp_network, 'O');
}

static uint8_t ak_open(uint8_t key, uint8_t mode)
{
    if (!sp_get_fuji_id())
        return 0;
    PACKET(6);
    *(uint16_t *)(sp_payload + 2) = ak_creator_id;
    sp_payload[4] = ak_app_id;
    sp_payload[5] = key;
    sp_payload[6] = mode;
    sp_payload[7] = 0;
    return !sp_control(sp_fuji_id, 0xDC);
}

bool fuji_read_appkey_common(uint8_t key, uint16_t *len, uint8_t *to)
{
    if (!ak_open(key, 0) || sp_status(sp_fuji_id, 0xDD))
        return 0;
    if (sp_count > 64)
        sp_count = 64;
    memcpy(to, sp_payload, sp_count);
    *len = sp_count;
    return 1;
}

bool fuji_write_appkey(uint8_t key, uint16_t len, uint8_t *from)
{
    if (!ak_open(key, 1))
        return 0;
    PACKET(len);
    memcpy(sp_payload + 2, from, len);
    return !sp_control(sp_fuji_id, 0xDE);
}
UI_CODE_END
