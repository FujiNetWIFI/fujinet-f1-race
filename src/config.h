/* config.h -- where the game looks for its server when the lobby has not
 * said (the Makefile's SERVER; fujinet.online:9918 if it is not given). */
#ifndef CONFIG_H
#define CONFIG_H

#include "server.h"             /* gen/: DEFAULT_SERVER, from `make ... SERVER=host:port` */

#define F1_APPKEY 0x16          /* the lobby's key for FujiNet F1 Racer */
#define F1_PORT   9918

#endif
