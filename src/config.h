/* config.h -- where the game looks for its server when the lobby has not
 * said (a rig's build gives its own with -DDEFAULT_SERVER=...). */
#ifndef CONFIG_H
#define CONFIG_H

#define F1_APPKEY 0x16          /* the lobby's key for FujiNet F1 Racer */
#define F1_PORT   9918
#ifndef DEFAULT_SERVER
#define DEFAULT_SERVER "tcp://fujinet.online:9918"
#endif

#endif
