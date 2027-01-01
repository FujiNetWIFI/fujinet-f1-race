/*
 * nestest.c -- a first build's main: the first circuit, and the picture of
 * wherever a rig pokes the car (car_slice, car_frac, car_lat).
 */
#include <stdint.h>
#include <string.h>
#include "race.h"
#include "nes.h"

void road_pre(void);
void road_rows(void);
extern const uint8_t test_tracks[], test_at_lo[], test_at_hi[], test_len_lo[], test_len_hi[];

void main(void)
{
    const uint8_t *p = test_tracks + (test_at_lo[0] | (uint16_t)test_at_hi[0] << 8);
    uint16_t n = test_len_lo[0] | (uint16_t)test_len_hi[0] << 8;
    uint8_t k;

    track_begin();
    while (n) {
        k = n > 200 ? 200 : (uint8_t)n;
        track_feed(p, k);
        p += k;
        n -= k;
    }
    track_end();
    car_slice = 40;
    car_frac = (uint16_t)128 << 8;
    car_lat = 10 << 8;
    disp_mode = 2;
    for (;;) {
        while (made)
            ;
        road_pre();
        road_rows();
        made = 1;
    }
}
