; lvars.inc -- the link's cells while no race is on: the rows' of the road.
PIECE   EQU     128             ; bytes of the circuit asked for at once
LV      EQU     ROWX
TAT     EQU     LV              ; the circuit: the next byte wanted (two),
TLEN    EQU     LV+2            ;   how many it has,
TSUM    EQU     LV+4            ;   their sums as the room gives them,
TS      EQU     LV+6            ;   and as they are come to
STG     EQU     LV+8            ; the loader: what is coming (0 head, 1 runs, 2 things, 3 the rest)
GN      EQU     LV+9            ;   bytes of it had
GRP     EQU     LV+10           ;   (four)
NRUN    EQU     LV+14           ;   runs still to come
NTH     EQU     LV+15           ;   things
OUTR    EQU     LV+16           ;   runs kept
OUTT    EQU     LV+17           ;   things kept
CURL    EQU     LV+18           ;   a run being put together: its slices,
CURB    EQU     LV+19           ;   its bend
GEND    EQU     LV+22           ;   the frame's zero
TWAIT   EQU     LV+26           ; frames since a piece was asked for
ASEQ    EQU     LV+27
SLEN    EQU     LV+29           ; slices (two)
T1      EQU     LV+31
T2      EQU     LV+32
T3      EQU     LV+33
RAW     EQU     ROWX+34         ; a frame going out (its first fourteen bytes)

